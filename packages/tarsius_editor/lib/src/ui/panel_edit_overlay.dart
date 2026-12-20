import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/dashboard_editor.dart';
import 'dialogs.dart';
import 'panel_editor_dialog.dart';

/// Registered through [editorOverrides]; wraps each panel while editing.
Widget editDecorator(
  BuildContext context,
  DashboardDefinition dashboard,
  PanelDefinition panel,
  Widget child,
) => dashboard.readOnly
    ? child
    : PanelEditOverlay(dashboard: dashboard, panel: panel, child: child);

class PanelEditOverlay extends ConsumerWidget {
  const PanelEditOverlay({
    super.key,
    required this.dashboard,
    required this.panel,
    required this.child,
  });

  final DashboardDefinition dashboard;
  final PanelDefinition panel;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editor = ref.read(dashboardEditorProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    final index = dashboard.panels.indexWhere((p) => p.id == panel.id);
    final last = dashboard.panels.length - 1;

    Widget action(IconData icon, String tip, VoidCallback? onTap) => IconButton(
      icon: Icon(icon, size: 18),
      tooltip: tip,
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 30, height: 30),
      padding: EdgeInsets.zero,
    );

    return Stack(
      children: [
        Positioned.fill(child: child),
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(
                  color: scheme.primary.withValues(alpha: .7),
                  width: 2,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        Positioned(
          top: 6,
          right: 6,
          child: Material(
            elevation: 2,
            color: scheme.surfaceContainerHighest.withValues(alpha: .95),
            borderRadius: BorderRadius.circular(8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                action(
                  Icons.arrow_back,
                  'Move earlier',
                  index > 0
                      ? () => editor.movePanel(dashboard.id, panel.id, -1)
                      : null,
                ),
                action(
                  Icons.arrow_forward,
                  'Move later',
                  index < last
                      ? () => editor.movePanel(dashboard.id, panel.id, 1)
                      : null,
                ),
                action(Icons.edit_outlined, 'Edit panel', () async {
                  final updated = await showPanelEditor(
                    context,
                    initial: panel,
                  );
                  if (updated != null)
                    editor.updatePanel(dashboard.id, updated);
                }),
                action(
                  Icons.copy_outlined,
                  'Duplicate',
                  () => editor.duplicatePanel(dashboard.id, panel.id),
                ),
                action(Icons.delete_outline, 'Delete', () async {
                  final ok = await confirm(
                    context,
                    title: 'Delete panel?',
                    message:
                        '"${panel.title}" will be removed. You can undo this.',
                  );
                  if (ok) editor.removePanel(dashboard.id, panel.id);
                }),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
