import 'rbac.dart';

class Session {
  const Session({required this.token, required this.principal, this.expiresAt});

  /// Opaque bearer token (kept in secure storage, never in the data store).
  final String token;
  final Principal principal;

  /// Null means the session does not expire (development / trusted embeds).
  final DateTime? expiresAt;

  bool isExpired(DateTime now) => expiresAt != null && !expiresAt!.isAfter(now);
}

class AuthException implements Exception {
  AuthException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Authentication backend. Password-based flows are covered here; an OIDC
/// implementation would trigger its browser redirect from [signIn] and ignore
/// the credentials.
abstract class AuthProvider {
  String get name;

  /// True on first run of a backend that has no users yet.
  Future<bool> needsSetup() async => false;

  Future<Session> completeSetup({
    required String username,
    required String displayName,
    required String password,
  }) =>
      throw UnsupportedError('First-run setup is not supported by $name');

  Future<Session?> restore();
  Future<Session> signIn({required String username, required String password});
  Future<void> signOut();
}
