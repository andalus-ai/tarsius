import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/dashboard_editor.dart';
import 'dialogs.dart';
import 'panel_editor_dialog.dart';

/// Pick a panel type, configure it in the editor dialog, then append it to
/// [dashboard]. Shared by the toolbar and the empty-dashboard prompt.
Future<void> addPanelFlow(
  BuildContext context,
  WidgetRef ref,
  DashboardDefinition dashboard,
) async {
  final type = await showPanelTypePicker(context);
  if (type == null || !context.mounted) return;
  final saved = await showPanelEditor(
    context,
    initial: defaultPanelFor(type, id: uniquePanelId(dashboard, type.name)),
    isNew: true,
  );
  if (saved != null)
    ref.read(dashboardEditorProvider.notifier).addPanel(dashboard.id, saved);
}
