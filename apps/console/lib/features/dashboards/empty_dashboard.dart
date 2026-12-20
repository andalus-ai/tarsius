import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_editor/tarsius_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shown for a dashboard with no panels, with the next step one click away.
class EmptyDashboard extends ConsumerWidget {
  const EmptyDashboard({super.key, required this.dashboard});
  final DashboardDefinition dashboard;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canEdit =
        !dashboard.readOnly &&
        ref
            .watch(accessCheckerProvider)
            .canAnywhere(Permission.dashboardsWrite);
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.dashboard_customize_outlined,
              size: 56,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              'This dashboard is empty',
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              canEdit
                  ? 'Add panels to chart metrics, logs, traces or business events.'
                  : 'There is nothing to show here yet.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            if (canEdit) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.add_chart),
                label: const Text('Add your first panel'),
                onPressed: () {
                  ref.read(dashboardEditorProvider.notifier).setEditing(true);
                  addPanelFlow(context, ref, dashboard);
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
