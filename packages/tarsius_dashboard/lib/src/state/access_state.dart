import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'scope_state.dart';

/// Who may do what. Defaults to allow-all (embeds, tests); the console
/// overrides it with the signed-in user's policy.
final accessCheckerProvider = Provider<AccessChecker>(
  (ref) => const AllowAllAccess(),
);

/// Permission check in the currently selected scope.
final canProvider = Provider.family<bool, Permission>(
  (ref, permission) => ref
      .watch(accessCheckerProvider)
      .can(permission, scope: ref.watch(scopeProvider)),
);
