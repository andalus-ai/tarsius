import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/auth_overrides.dart';
import '../state/auth_state.dart';
import 'setup_page.dart';
import 'sign_in_page.dart';

/// Shows setup / sign-in until a session exists, then [child].
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(authStateProvider)) {
        AuthLoading() => const Scaffold(body: LoadingView()),
        AuthNeedsSetup() => const SetupPage(),
        AuthSignedOut(:final message) => SignInPage(message: message),
        AuthSignedIn() => _Authenticated(child: child),
      };
}

class _Authenticated extends ConsumerWidget {
  const _Authenticated({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(authScopeGuardProvider);
    ref.watch(auditBinderProvider);
    return child;
  }
}
