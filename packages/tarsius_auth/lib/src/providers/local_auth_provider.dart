import 'dart:convert';

import 'package:tarsius_core/tarsius_core.dart';

import '../crypto/password_hasher.dart';
import 'local_user.dart';
import 'user_directory.dart';

/// Self-contained accounts for small self-hosted installs and demos.
///
/// Passwords are PBKDF2-hashed with per-user salts and stored in [store];
/// session tokens live in [secrets]. This protects the *console UI* on a
/// device you control; it is not a substitute for server-side authentication
/// when telemetry is reachable by other means (use [RemoteAuthProvider]).
class LocalAuthProvider extends AuthProvider implements UserDirectory {
  LocalAuthProvider({
    required KeyValueStore store,
    required KeyValueStore secrets,
    this.hasher = const PasswordHasher(),
    this.sessionLength = const Duration(hours: 8),
    this.maxFailedAttempts = 5,
    DateTime Function()? clock,
  }) : _store = store,
       _secrets = secrets,
       _clock = clock ?? DateTime.now;

  static const usersKey = 'tarsius.auth.users';
  static const sessionKey = 'tarsius.auth.session';
  static const minPasswordLength = 10;

  final KeyValueStore _store;
  final KeyValueStore _secrets;
  final PasswordHasher hasher;
  final Duration sessionLength;
  final int maxFailedAttempts;
  final DateTime Function() _clock;

  @override
  String get name => 'Local accounts';

  // ---- persistence -------------------------------------------------------

  Future<List<LocalUser>> _load() async {
    final raw = await _store.read(usersKey);
    if (raw == null) return [];
    try {
      final env = jsonDecode(raw) as Map<String, dynamic>;
      return [
        for (final u in (env['users'] as List))
          LocalUser.fromJson(Map<String, dynamic>.from(u as Map)),
      ];
    } catch (_) {
      // Never silently reset: an unreadable user store must not become "first run".
      throw AuthException(
        'The saved user accounts are unreadable. Restore them from a backup.',
      );
    }
  }

  Future<void> _save(List<LocalUser> users) => _store.write(
    usersKey,
    jsonEncode({'v': 1, 'users': users.map((u) => u.toJson()).toList()}),
  );

  static String? passwordProblem(String password) =>
      password.length < minPasswordLength
      ? 'Use at least $minPasswordLength characters.'
      : null;

  static String _normalize(String username) => username.trim().toLowerCase();

  Future<LocalUser> _newUser({
    required String username,
    required String displayName,
    required String password,
    required List<RoleAssignment> assignments,
  }) async {
    final salt = PasswordHasher.randomBytes(16);
    final hash = await hasher.derive(password, salt);
    return LocalUser(
      id: 'user-${DateTime.now().microsecondsSinceEpoch}',
      username: _normalize(username),
      displayName: displayName.trim().isEmpty
          ? username.trim()
          : displayName.trim(),
      salt: base64.encode(salt),
      hash: base64.encode(hash),
      iterations: hasher.iterations,
      assignments: assignments,
    );
  }

  // ---- AuthProvider ------------------------------------------------------

  @override
  Future<bool> needsSetup() async => (await _load()).isEmpty;

  @override
  Future<Session> completeSetup({
    required String username,
    required String displayName,
    required String password,
  }) async {
    if ((await _load()).isNotEmpty)
      throw AuthException('Setup was already completed.');
    if (_normalize(username).isEmpty)
      throw AuthException('Username is required.');
    final problem = passwordProblem(password);
    if (problem != null) throw AuthException(problem);
    final admin = await _newUser(
      username: username,
      displayName: displayName,
      password: password,
      assignments: const [RoleAssignment(roleId: 'admin')],
    );
    await _save([admin]);
    return _startSession(admin);
  }

  @override
  Future<Session> signIn({
    required String username,
    required String password,
  }) async {
    final users = await _load();
    final index = users.indexWhere((u) => u.username == _normalize(username));
    const generic = 'Invalid username or password.';
    if (index < 0) {
      await hasher.derive(password, List.filled(16, 0)); // equalise timing
      throw AuthException(generic);
    }
    final user = users[index];
    final now = _clock();
    if (user.lockedUntil != null && user.lockedUntil!.isAfter(now)) {
      final wait = user.lockedUntil!.difference(now).inSeconds + 1;
      throw AuthException('Too many failed attempts. Try again in ${wait}s.');
    }
    final derived = await hasher.derive(
      password,
      base64.decode(user.salt),
      iterations: user.iterations,
    );
    if (!PasswordHasher.constantTimeEquals(derived, base64.decode(user.hash))) {
      final failures = user.failedAttempts + 1;
      DateTime? lock;
      if (failures >= maxFailedAttempts) {
        final seconds =
            30 * (1 << (failures - maxFailedAttempts).clamp(0, 5).toInt());
        lock = now.add(Duration(seconds: seconds > 900 ? 900 : seconds));
      }
      users[index] = user.copyWith(failedAttempts: failures, lockedUntil: lock);
      await _save(users);
      throw AuthException(generic);
    }
    if (user.disabled) throw AuthException('This account is disabled.');
    users[index] = user.copyWith(failedAttempts: 0, clearLock: true);
    await _save(users);
    return _startSession(users[index]);
  }

  Future<Session> _startSession(LocalUser user) async {
    final token = base64Url.encode(PasswordHasher.randomBytes(32));
    final expires = _clock().add(sessionLength);
    await _secrets.write(
      sessionKey,
      jsonEncode({
        'userId': user.id,
        'token': token,
        'expiresAt': expires.toUtc().toIso8601String(),
      }),
    );
    return Session(token: token, principal: user.principal, expiresAt: expires);
  }

  @override
  Future<Session?> restore() async {
    final raw = await _secrets.read(sessionKey);
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final expires = DateTime.parse(j['expiresAt'] as String);
      if (!expires.isAfter(_clock())) throw const FormatException('expired');
      final users = await _load();
      final user = users
          .where((u) => u.id == j['userId'] && !u.disabled)
          .firstOrNull;
      if (user == null) throw const FormatException('unknown user');
      // Roles are re-read from the user store, so changes apply on restore.
      return Session(
        token: j['token'] as String,
        principal: user.principal,
        expiresAt: expires,
      );
    } catch (_) {
      await _secrets.delete(sessionKey);
      return null;
    }
  }

  @override
  Future<void> signOut() => _secrets.delete(sessionKey);

  // ---- UserDirectory -----------------------------------------------------

  UserSummary _summary(LocalUser u) => UserSummary(
    id: u.id,
    username: u.username,
    displayName: u.displayName,
    assignments: u.assignments,
    disabled: u.disabled,
  );

  @override
  Future<List<UserSummary>> list() async =>
      [for (final u in await _load()) _summary(u)]
        ..sort((a, b) => a.username.compareTo(b.username));

  @override
  Future<UserSummary> create({
    required String username,
    required String displayName,
    required String password,
    required List<RoleAssignment> assignments,
  }) async {
    final users = await _load();
    final name = _normalize(username);
    if (name.isEmpty) throw AuthException('Username is required.');
    if (users.any((u) => u.username == name))
      throw AuthException('That username is already taken.');
    final problem = passwordProblem(password);
    if (problem != null) throw AuthException(problem);
    final user = await _newUser(
      username: name,
      displayName: displayName,
      password: password,
      assignments: assignments,
    );
    await _save([...users, user]);
    return _summary(user);
  }

  /// A change is rejected when it would leave nobody able to manage users.
  void _ensureAdminRemains(List<LocalUser> after) {
    if (!after.any((u) => u.canManageUsers)) {
      throw AuthException(
        'At least one active user must keep the Platform administrator role.',
      );
    }
  }

  @override
  Future<UserSummary> update(
    String id, {
    required String displayName,
    required List<RoleAssignment> assignments,
    required bool disabled,
  }) async {
    final users = await _load();
    final i = users.indexWhere((u) => u.id == id);
    if (i < 0) throw AuthException('User not found.');
    users[i] = users[i].copyWith(
      displayName: displayName.trim().isEmpty
          ? users[i].displayName
          : displayName.trim(),
      assignments: assignments,
      disabled: disabled,
    );
    _ensureAdminRemains(users);
    await _save(users);
    return _summary(users[i]);
  }

  @override
  Future<void> setPassword(String id, String newPassword) async {
    final problem = passwordProblem(newPassword);
    if (problem != null) throw AuthException(problem);
    final users = await _load();
    final i = users.indexWhere((u) => u.id == id);
    if (i < 0) throw AuthException('User not found.');
    final salt = PasswordHasher.randomBytes(16);
    final hash = await hasher.derive(newPassword, salt);
    users[i] = users[i].copyWith(
      salt: base64.encode(salt),
      hash: base64.encode(hash),
      iterations: hasher.iterations,
      failedAttempts: 0,
      clearLock: true,
    );
    await _save(users);
  }

  @override
  Future<void> delete(String id) async {
    final users = await _load();
    final after = users.where((u) => u.id != id).toList();
    if (after.length == users.length) throw AuthException('User not found.');
    _ensureAdminRemains(after);
    await _save(after);
  }
}
