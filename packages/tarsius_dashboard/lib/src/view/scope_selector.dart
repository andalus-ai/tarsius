// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/scope_state.dart';

class _Select extends StatelessWidget {
  const _Select({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });
  final String label;
  final String? value;
  final List<String> items;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 190,
    child: DropdownButtonFormField<String>(
      value: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: const OutlineInputBorder(),
        prefixIcon: Icon(
          label == 'Application' ? Icons.apps : Icons.layers_outlined,
          size: 18,
        ),
      ),
      items: [
        for (final i in items)
          DropdownMenuItem(
            value: i,
            child: Text(i, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: items.isEmpty ? null : (v) => v == null ? null : onChanged(v),
    ),
  );
}

/// Labelled application / environment selectors, limited to what the user may open.
class ScopeSelector extends ConsumerWidget {
  const ScopeSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = ref.watch(scopeProvider);
    final apps = ref.watch(applicationCatalogProvider);
    final envs = ref.watch(environmentCatalogProvider);
    final notifier = ref.read(scopeProvider.notifier);
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      children: [
        _Select(
          label: 'Application',
          value: apps.contains(scope.applicationId)
              ? scope.applicationId
              : null,
          items: apps,
          onChanged: notifier.setApplication,
        ),
        _Select(
          label: 'Environment',
          value: envs.contains(scope.environmentId)
              ? scope.environmentId
              : null,
          items: envs,
          onChanged: notifier.setEnvironment,
        ),
      ],
    );
  }
}
