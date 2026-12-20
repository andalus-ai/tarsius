import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'state/dashboard_editor.dart';
import 'ui/panel_edit_overlay.dart';

/// Add to the app's `ProviderScope.overrides` to draw edit controls on panels
/// while edit mode is on (embeds simply don't include it).
final List<Override> editorOverrides = [
  panelDecoratorProvider.overrideWith((ref) {
    final editing = ref.watch(dashboardEditorProvider.select((s) => s.editing));
    final allowed = ref
        .watch(accessCheckerProvider)
        .canAnywhere(Permission.dashboardsWrite);
    return editing && allowed ? editDecorator : null;
  }),
];
