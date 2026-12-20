import 'package:tarsius_core/tarsius_core.dart';

class UserSummary {
  const UserSummary({
    required this.id,
    required this.username,
    required this.displayName,
    required this.assignments,
    required this.disabled,
  });
  final String id;
  final String username;
  final String displayName;
  final List<RoleAssignment> assignments;
  final bool disabled;
}

/// User administration, implemented by backends that own their users.
/// Errors are reported as [AuthException] with a message safe to show.
abstract interface class UserDirectory {
  Future<List<UserSummary>> list();
  Future<UserSummary> create({
    required String username,
    required String displayName,
    required String password,
    required List<RoleAssignment> assignments,
  });
  Future<UserSummary> update(
    String id, {
    required String displayName,
    required List<RoleAssignment> assignments,
    required bool disabled,
  });
  Future<void> setPassword(String id, String newPassword);
  Future<void> delete(String id);
}
