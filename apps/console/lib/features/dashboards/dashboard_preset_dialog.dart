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
                Builder(
                  builder: (tileContext) {
                    final validation = DashboardPresetValidator.validate(
                      preset,
                      providers: ref.read(providerConfigsProvider),
                      remoteQueryClientAvailable:
                          ref.read(monitoringQueryClientProvider) != null,
                    );
                    final installed = ref
                        .read(userDashboardsProvider.notifier)
                        .isPresetInstalled(preset.id);
                    final canUpgrade = ref.read(userDashboardsProvider).any(
                          (dashboard) =>
                              dashboard.id == preset.dashboard.id &&
                              dashboard.presetVersion != null &&
                              dashboard.presetVersion! < preset.version,
                        );
                    return ExpansionTile(
                      key: ValueKey(preset.id),
                      title: Text(preset.title),
                      subtitle: Text(
                        !validation.isCompatible
                            ? '${preset.description} · Needs provider setup'
                            : validation.warningCount > 0
                                ? '${preset.description} · Compatibility unverified'
                                : preset.description,
                      ),
                      children: [
                        for (final panel in preset.dashboard.panels)
                          ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.dashboard_customize_outlined,
                              size: 18,
                            ),
                            title: Text(panel.title),
                            subtitle: Text(panel.type.name),
                          ),
                        if (validation.issues.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  validation.isCompatible
                                      ? 'Compatibility notes'
                                      : 'Cannot install yet',
                                  style: Theme.of(tileContext)
                                      .textTheme
                                      .titleSmall,
                                ),
                                for (final issue in validation.issues)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      '• ${issue.panelTitle}: ${issue.message}',
                                      style: Theme.of(tileContext)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (canUpgrade)
                                TextButton.icon(
                                  icon: const Icon(Icons.upgrade),
                                  label: const Text('Upgrade'),
                                  onPressed: validation.isCompatible
                                      ? () {
                                          final result = ref
                                              .read(userDashboardsProvider
                                                  .notifier)
                                              .upgradePreset(preset.id);
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text(result.upgraded
                                                  ? 'Preset upgraded: ${result.updatedPanels} updated, ${result.addedPanels} added, ${result.preservedPanels} customized panels preserved.'
                                                  : result.message),
                                            ),
                                          );
                                        }
                                      : null,
                                ),
                              TextButton(
                                onPressed: () =>
                                    Navigator.pop(dialogContext),
                                child: const Text('Close'),
                              ),
                              const SizedBox(width: 8),
                              FilledButton.icon(
                                icon: Icon(installed
                                    ? Icons.open_in_new
                                    : Icons.add),
                                label: Text(!validation.isCompatible
                                    ? 'Unavailable'
                                    : installed
                                        ? 'Open installed'
                                        : 'Install copy'),
                                onPressed: installed || validation.isCompatible
                                    ? () {
                                        final dashboard = ref
                                            .read(userDashboardsProvider
                                                .notifier)
                                            .installPreset(preset.id);
                                        ref
                                            .read(selectedDashboardIdProvider
                                                .notifier)
                                            .select(dashboard.id);
                                        Navigator.pop(dialogContext);
                                      },
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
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
