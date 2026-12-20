import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/dashboard_editor.dart';
import 'dialogs.dart';
import 'panel_editor_dialog.dart';

/// Edit controls for the active dashboard: create, edit mode, add panel,
/// undo/redo, properties, duplicate, delete.
class DashboardEditToolbar extends ConsumerWidget {
  const DashboardEditToolbar({super.key});

  Future<void> _newDashboard(BuildContext context, WidgetRef ref) async {
    final props = await showDashboardPropertiesDialog(context);
    if (props != null) {
      ref
          .read(dashboardEditorProvider.notifier)
          .createDashboard(props.name, props.description);
    }
  }

  Future<void> _addPanel(
    BuildContext context,
    WidgetRef ref,
    DashboardDefinition d,
  ) async {
    final type = await showPanelTypePicker(context);
    if (type == null || !context.mounted) return;
    final saved = await showPanelEditor(
      context,
      initial: defaultPanelFor(type, id: uniquePanelId(d, type.name)),
      isNew: true,
    );
    if (saved != null)
      ref.read(dashboardEditorProvider.notifier).addPanel(d.id, saved);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(activeDashboardProvider);
    final state = ref.watch(dashboardEditorProvider);
    final editor = ref.read(dashboardEditorProvider.notifier);
    final editable = active != null && !active.readOnly;
    if (!ref
        .watch(accessCheckerProvider)
        .canAnywhere(Permission.dashboardsWrite)) {
      return const SizedBox.shrink();
    }

    return Wrap(
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TextButton.icon(
          onPressed: () => _newDashboard(context, ref),
          icon: const Icon(Icons.add),
          label: const Text('New dashboard'),
        ),
        if (active != null && !editable)
          FilledButton.tonalIcon(
            onPressed: () => editor.duplicateDashboard(active.id),
            icon: const Icon(Icons.copy_all_outlined),
            label: const Text('Duplicate to edit'),
          ),
        if (editable)
          FilledButton.tonalIcon(
            onPressed: () => editor.setEditing(!state.editing),
            icon: Icon(state.editing ? Icons.check : Icons.edit_outlined),
            label: Text(state.editing ? 'Done' : 'Edit'),
          ),
        if (editable && state.editing) ...[
          FilledButton.icon(
            onPressed: () => _addPanel(context, ref, active),
            icon: const Icon(Icons.add_chart),
            label: const Text('Add panel'),
          ),
          IconButton(
            tooltip: 'Undo',
            icon: const Icon(Icons.undo),
            onPressed: state.canUndo ? editor.undo : null,
          ),
          IconButton(
            tooltip: 'Redo',
            icon: const Icon(Icons.redo),
            onPressed: state.canRedo ? editor.redo : null,
          ),
          IconButton(
            tooltip: 'Rename / description',
            icon: const Icon(Icons.drive_file_rename_outline),
            onPressed: () async {
              final props = await showDashboardPropertiesDialog(
                context,
                existing: active,
              );
              if (props != null)
                editor.updateProperties(
                  active.id,
                  props.name,
                  props.description,
                );
            },
          ),
          IconButton(
            tooltip: 'Duplicate dashboard',
            icon: const Icon(Icons.copy_all_outlined),
            onPressed: () => editor.duplicateDashboard(active.id),
          ),
          IconButton(
            tooltip: 'Delete dashboard',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await confirm(
                context,
                title: 'Delete dashboard?',
                message:
                    '"${active.name}" and its ${active.panels.length} panels will be deleted.',
              );
              if (ok) editor.deleteDashboard(active.id);
            },
          ),
        ],
      ],
    );
  }
}
