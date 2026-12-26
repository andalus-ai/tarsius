import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Lets users inspect built-in presets before installing an editable copy.
Future<void> showDashboardPresetDialog(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Dashboard templates'),
      content: SizedBox(
        width: 560,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 560),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final preset in DashboardPresetCatalog.all)
                ExpansionTile(
                  key: ValueKey(preset.id),
                  title: Text(preset.title),
                  subtitle: Text(preset.description),
                  children: [
                    for (final panel in preset.dashboard.panels)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.dashboard_customize_outlined, size: 18),
                        title: Text(panel.title),
                        subtitle: Text(panel.type.name),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (ref.read(userDashboardsProvider).any((d) =>
                              d.id == preset.dashboard.id &&
                              d.presetVersion != null &&
                              d.presetVersion! < preset.version))
                            TextButton.icon(
                              icon: const Icon(Icons.upgrade),
                              label: const Text('Upgrade'),
                              onPressed: () {
                                final result = ref
                                    .read(userDashboardsProvider.notifier)
                                    .upgradePreset(preset.id);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(result.upgraded
                                        ? 'Preset upgraded: ${result.updatedPanels} updated, ${result.addedPanels} added, ${result.preservedPanels} customized panels preserved.'
                                        : result.message),
                                  ),
                                );
                              },
                            ),
                          TextButton(
                            onPressed: () => Navigator.pop(dialogContext),
                            child: const Text('Close'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            icon: Icon(ref.read(userDashboardsProvider.notifier).isPresetInstalled(preset.id) ? Icons.open_in_new : Icons.add),
                            label: Text(ref.read(userDashboardsProvider.notifier).isPresetInstalled(preset.id) ? 'Open installed' : 'Install copy'),
                            onPressed: () {
                              final dashboard = ref.read(userDashboardsProvider.notifier).installPreset(preset.id);
                              ref.read(selectedDashboardIdProvider.notifier).select(dashboard.id);
                              Navigator.pop(dialogContext);
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}