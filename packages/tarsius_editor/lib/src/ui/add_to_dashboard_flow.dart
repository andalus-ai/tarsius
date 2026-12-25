import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';

import '../state/dashboard_editor.dart';
import 'dashboard_destination_picker.dart';
import 'panel_editor_dialog.dart';

typedef AddedPanel = ({String dashboardId, String dashboardName});

/// Turns an explorer query into a dashboard panel: pick a destination, tweak
/// the panel in the editor (with live preview), then add it. Nothing is
/// created or changed until the editor is confirmed. Returns where the panel
/// went, or null if the user cancelled.
Future<AddedPanel?> addQueryToDashboardFlow(
  BuildContext context,
  WidgetRef ref, {
  required PanelType type,
  required QuerySpec spec,
  required String suggestedTitle,
}) async {
  final dashboards = ref.read(userDashboardsProvider);
  final destination = await showDashboardDestinationPicker(context, dashboards);
  if (destination == null || !context.mounted) return null;

  final initial = defaultPanelFor(
    type,
  ).copyWith(title: suggestedTitle, query: spec, unit: '');
  final saved = await showPanelEditor(context, initial: initial, isNew: true);
  if (saved == null) return null;

  final editor = ref.read(dashboardEditorProvider.notifier);
  final String id;
  final String name;
  final existing = destination.existingId;
  if (existing != null) {
    id = existing;
    name =
        dashboards.where((d) => d.id == id).map((d) => d.name).firstOrNull ??
        id;
    ref.read(selectedDashboardIdProvider.notifier).select(id);
  } else {
    name = destination.newName!;
    id = editor.createDashboard(name, '');
  }
  editor.addPanel(id, saved);
  return (dashboardId: id, dashboardName: name);
}
