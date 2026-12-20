import 'package:tarsius_core/tarsius_core.dart';

class LocalUser {
  const LocalUser({
    required this.id,
    required this.username,
    required this.displayName,
    required this.salt,
    required this.hash,
    required this.iterations,
    required this.assignments,
    this.disabled = false,
    this.failedAttempts = 0,
    this.lockedUntil,
  });

  final String id;
  final String username;
  final String displayName;
  final String salt; // base64
  final String hash; // base64
  final int iterations;
  final List<RoleAssignment> assignments;
  final bool disabled;
  final int failedAttempts;
  final DateTime? lockedUntil;

  Principal get principal =>
      Principal(id: id, displayName: displayName, assignments: assignments);

  /// True when the user holds the global permission to manage users.
  bool get canManageUsers =>
      !disabled && PolicyAccessChecker(principal).can(Permission.usersManage);

  LocalUser copyWith({
    String? displayName,
    String? salt,
    String? hash,
    int? iterations,
    List<RoleAssignment>? assignments,
    bool? disabled,
    int? failedAttempts,
    DateTime? lockedUntil,
    bool clearLock = false,
  }) => LocalUser(
    id: id,
    username: username,
    displayName: displayName ?? this.displayName,
    salt: salt ?? this.salt,
    hash: hash ?? this.hash,
    iterations: iterations ?? this.iterations,
    assignments: assignments ?? this.assignments,
    disabled: disabled ?? this.disabled,
    failedAttempts: failedAttempts ?? this.failedAttempts,
    lockedUntil: clearLock ? null : (lockedUntil ?? this.lockedUntil),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'displayName': displayName,
    'salt': salt,
    'hash': hash,
    'iterations': iterations,
    'assignments': assignments.map((a) => a.toJson()).toList(),
    'disabled': disabled,
    'failedAttempts': failedAttempts,
    if (lockedUntil != null)
      'lockedUntil': lockedUntil!.toUtc().toIso8601String(),
  };

  factory LocalUser.fromJson(Map<String, dynamic> j) => LocalUser(
    id: j['id'] as String,
    username: j['username'] as String,
    displayName: j['displayName'] as String,
    salt: j['salt'] as String,
    hash: j['hash'] as String,
    iterations: j['iterations'] as int,
    assignments: [
      for (final a in (j['assignments'] as List))
        RoleAssignment.fromJson(Map<String, dynamic>.from(a as Map)),
    ],
    disabled: (j['disabled'] as bool?) ?? false,
    failedAttempts: (j['failedAttempts'] as int?) ?? 0,
    lockedUntil: j['lockedUntil'] == null
        ? null
        : DateTime.parse(j['lockedUntil'] as String),
  );
}
