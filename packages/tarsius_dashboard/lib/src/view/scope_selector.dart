import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/scope_state.dart';

class ScopeSelector extends ConsumerWidget {
  const ScopeSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = ref.watch(scopeProvider);
    final apps = ref.watch(applicationCatalogProvider);
    final envs = ref.watch(environmentCatalogProvider);
    final notifier = ref.read(scopeProvider.notifier);
    return Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
      const Icon(Icons.apps, size: 18),
      DropdownButton<String>(
        value: apps.contains(scope.applicationId) ? scope.applicationId : null,
        underline: const SizedBox.shrink(),
        items: [for (final a in apps) DropdownMenuItem(value: a, child: Text(a))],
        onChanged: (v) => v == null ? null : notifier.setApplication(v),
      ),
      DropdownButton<String>(
        value: envs.contains(scope.environmentId) ? scope.environmentId : null,
        underline: const SizedBox.shrink(),
        items: [for (final e in envs) DropdownMenuItem(value: e, child: Text(e))],
        onChanged: (v) => v == null ? null : notifier.setEnvironment(v),
      ),
    ]);
  }
}
