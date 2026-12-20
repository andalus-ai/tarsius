import 'package:tarsius_core/tarsius_core.dart';

/// Always signed in as a fixed principal. For development, tests and trusted
/// single-user deployments only - it performs no authentication.
class StaticAuthProvider extends AuthProvider {
  StaticAuthProvider(this.principal);
  final Principal principal;

  /// An administrator with every permission.
  factory StaticAuthProvider.admin() => StaticAuthProvider(
    const Principal(
      id: 'dev-admin',
      displayName: 'Development admin',
      assignments: [RoleAssignment(roleId: 'admin')],
    ),
  );

  @override
  String get name => 'No authentication';

  Session get _session => Session(token: 'static', principal: principal);

  @override
  Future<Session?> restore() async => _session;

  @override
  Future<Session> signIn({
    required String username,
    required String password,
  }) async => _session;

  @override
  Future<void> signOut() async {}
}
