import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_editor/tarsius_editor.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dashboard_dialogs.dart';
import 'empty_dashboard.dart';
import 'dashboard_preset_dialog.dart';

class DashboardsPage extends ConsumerWidget {
  const DashboardsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboards = ref.watch(dashboardsProvider);
    final active = ref.watch(activeDashboardProvider);
    if (active == null) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Expanded(child: DashboardEditToolbar()),
                FilledButton.icon(
                  icon: const Icon(Icons.dashboard_customize_outlined),
                  label: const Text('Browse templates'),
                  onPressed: () => showDashboardPresetDialog(context, ref),
                ),
              ],
            ),
          ),
          const Expanded(
            child: EmptyView(message: 'No dashboards for this application'),
          ),
        ],
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final d in dashboards)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(d.name),
                            avatar: d.readOnly
                                ? const Icon(Icons.extension, size: 16)
                                : null,
                            selected: d.id == active.id,
                            onSelected: (_) => ref
                                .read(selectedDashboardIdProvider.notifier)
                                .select(d.id),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Browse dashboard templates',
                icon: const Icon(Icons.dashboard_customize_outlined),
                onPressed: () => showDashboardPresetDialog(context, ref),
              ),
              IconButton(
                tooltip: 'Export JSON',
                icon: const Icon(Icons.file_upload_outlined),
                onPressed: () => showExportDialog(context, active),
              ),
              IconButton(
                tooltip: 'Import JSON',
                icon: const Icon(Icons.file_download_outlined),
                onPressed: () => showImportDialog(context, ref),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(12, 0, 12, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: DashboardEditToolbar(),
          ),
        ),
        if (active.description.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Text(
                active.description,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        Expanded(
          child: active.panels.isEmpty
              ? EmptyDashboard(dashboard: active)
              : DashboardView(definition: active),
        ),
      ],
    );
  }
}
