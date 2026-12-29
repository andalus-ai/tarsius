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
                    final validationFuture =
                        DashboardPresetValidator.validateQueries(
                      preset,
                      providers: ref.read(providerConfigsProvider),
                      registry: ref.read(providerRegistryProvider),
                      resolveExpression: (expression) => renderQuery(
                        expression,
                        ref.read(scopeProvider),
                      ),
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
                    return FutureBuilder<DashboardPresetValidationResult>(
                      future: validationFuture,
                      builder: (context, snapshot) {
                        final validation = snapshot.data;
                        final loading = snapshot.connectionState !=
                            ConnectionState.done;
                        final compatible = validation?.isCompatible ?? false;
                        return ExpansionTile(
                          key: ValueKey(preset.id),
                          title: Text(preset.title),
                          subtitle: Text(
                            loading
                                ? '${preset.description} · Checking providers…'
                                : !compatible
                                    ? '${preset.description} · Needs provider setup'
                                    : validation!.warningCount > 0
                                        ? '${preset.description} · Some queries unverified'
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
                            if (loading)
                              const Padding(
                                padding: EdgeInsets.all(16),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                    SizedBox(width: 12),
                                    Text('Validating provider queries…'),
                                  ],
                                ),
                              ),
                            if (snapshot.hasError)
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 4, 16, 8),
                                child: Text(
                                  'Validation could not be completed: ${snapshot.error}',
                                  style: Theme.of(tileContext)
                                      .textTheme
                                      .bodySmall,
                                ),
                              ),
                            if (validation != null &&
                                validation.issues.isNotEmpty)
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 4, 16, 8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      compatible
                                          ? 'Compatibility notes'
                                          : 'Cannot install yet',
                                      style: Theme.of(tileContext)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                    for (final issue in validation.issues)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(top: 4),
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
                              padding:
                                  const EdgeInsets.fromLTRB(16, 4, 16, 12),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  if (canUpgrade)
                                    TextButton.icon(
                                      icon: const Icon(Icons.upgrade),
                                      label: const Text('Upgrade'),
                                      onPressed: !loading &&
                                              !snapshot.hasError &&
                                              compatible
                                          ? () {
                                              final result = ref
                                                  .read(userDashboardsProvider
                                                      .notifier)
                                                  .upgradePreset(preset.id);
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(
                                                SnackBar(
                                                  content: Text(
                                                    result.upgraded
                                                        ? 'Preset upgraded: ${result.updatedPanels} updated, ${result.addedPanels} added, ${result.preservedPanels} customized panels preserved.'
                                                        : result.message,
                                                  ),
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
                                    label: Text(
                                      installed
                                          ? 'Open installed'
                                          : loading
                                              ? 'Checking…'
                                              : compatible
                                                  ? 'Install copy'
                                                  : 'Unavailable',
                                    ),
                                    onPressed: installed ||
                                            (!loading &&
                                                !snapshot.hasError &&
                                                compatible)
                                        ? () {
                                            final dashboard = ref
                                                .read(userDashboardsProvider
                                                    .notifier)
                                                .installPreset(preset.id);
                                            ref
                                                .read(
                                                    selectedDashboardIdProvider
                                                        .notifier)
                                                .select(dashboard.id);
                                            Navigator.pop(dialogContext);
                                          }
                                        : null,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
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
