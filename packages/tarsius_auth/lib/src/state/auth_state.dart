import 'dart:async';

import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/user_directory.dart';
import 'audit_state.dart';

sealed class AuthState {
  const AuthState();
}

class AuthLoading extends AuthState {
  const AuthLoading();
}

class AuthNeedsSetup extends AuthState {
  const AuthNeedsSetup();
}

class AuthSignedOut extends AuthState {
  const AuthSignedOut([this.message]);
  final String? message;
}

class AuthSignedIn extends AuthState {
  const AuthSignedIn(this.session);
  final Session session;
}

/// The configured authentication backend (override in the host app).
final authProviderProvider = Provider<AuthProvider>(
  (ref) => throw UnimplementedError(
    'Override authProviderProvider with an AuthProvider.',
  ),
);

class AuthNotifier extends Notifier<AuthState> {
  Timer? _expiry;
  bool _disposed = false;

  @override
  AuthState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _expiry?.cancel();
    });
    Future.microtask(_init);
    return const AuthLoading();
  }

  AuthProvider get _provider => ref.read(authProviderProvider);

  Future<void> _init() async {
    try {
      if (await _provider.needsSetup()) {
        if (!_disposed) state = const AuthNeedsSetup();
        return;
      }
      final session = await _provider.restore();
      if (_disposed) return;
      session == null ? state = const AuthSignedOut() : _enter(session);
    } catch (e) {
      if (!_disposed) state = AuthSignedOut('$e');
    }
  }

  void _enter(Session session) {
    _expiry?.cancel();
    final expires = session.expiresAt;
    if (expires != null) {
      final left = expires.difference(DateTime.now());
      _expiry = Timer(
        left.isNegative ? Duration.zero : left,
        () => signOut(message: 'Your session expired.'),
      );
    }
    ref.read(auditActorProvider.notifier).state = session.principal.id;
    state = AuthSignedIn(session);
  }

  /// Returns an error message to show, or null on success.
  Future<String?> signIn(String username, String password) async {
    try {
      final session = await _provider.signIn(
        username: username,
        password: password,
      );
      _enter(session);
      ref
          .read(auditProvider.notifier)
          .record('auth.sign_in', target: session.principal.id);
      return null;
    } on AuthException catch (e) {
      ref
          .read(auditProvider.notifier)
          .record(
            'auth.sign_in_failed',
            actor: username.trim(),
            detail: e.message,
          );
      return e.message;
    } catch (e) {
      return 'Sign-in failed: $e';
    }
  }

  Future<String?> completeSetup(
    String username,
    String displayName,
    String password,
  ) async {
    try {
      final session = await _provider.completeSetup(
        username: username,
        displayName: displayName,
        password: password,
      );
      _enter(session);
      ref
          .read(auditProvider.notifier)
          .record('auth.setup_completed', target: session.principal.id);
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return 'Setup failed: $e';
    }
  }

  Future<void> signOut({String? message}) async {
    final current = state;
    if (current is AuthSignedIn) {
      ref
          .read(auditProvider.notifier)
          .record('auth.sign_out', target: current.session.principal.id);
    }
    _expiry?.cancel();
    try {
      await _provider.signOut();
    } finally {
      if (!_disposed) {
        ref.read(auditActorProvider.notifier).state = 'anonymous';
        state = AuthSignedOut(message);
      }
    }
  }
}

final authStateProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);

final principalProvider = Provider<Principal?>((ref) {
  final s = ref.watch(authStateProvider);
  return s is AuthSignedIn ? s.session.principal : null;
});

/// Set by the host when the backend manages users (e.g. `LocalAuthProvider`).
final userDirectoryProvider = Provider<UserDirectory?>((ref) => null);
