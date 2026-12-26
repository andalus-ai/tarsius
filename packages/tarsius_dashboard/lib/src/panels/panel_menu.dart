import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/access_state.dart';
import '../state/ui_prefs_state.dart';
import 'panel_decorator.dart';
import 'panel_registry.dart';

/// Marks the subtree of the full-screen viewer so its panel doesn't offer the
/// menu again.
class FullScreenMarker extends InheritedWidget {
  const FullScreenMarker({super.key, required super.child});

  static bool isInside(BuildContext context) =>
      context.getInheritedWidgetOfExactType<FullScreenMarker>() != null;

  @override
  bool updateShouldNotify(FullScreenMarker oldWidget) => false;
}

/// Opens [panel] in a full-screen dialog that shares the caller's providers
/// (so it also works inside an isolated embed).
Future<void> showPanelFullScreen(BuildContext context, PanelDefinition panel) {
  final container = ProviderScope.containerOf(context);
  return showDialog<void>(
    context: context,
    builder: (_) => UncontrolledProviderScope(
      container: container,
      child: FullScreenMarker(child: _FullScreenPanel(panel: panel)),
    ),
  );
}

class _FullScreenPanel extends ConsumerWidget {
  const _FullScreenPanel({required this.panel});
  final PanelDefinition panel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final builder = ref.watch(panelBuildersProvider)[panel.type];
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(title: Text(panel.title), leading: const CloseButton()),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child:
              builder?.call(context, panel) ??
              const EmptyView(message: 'No renderer for this type'),
        ),
      ),
    );
  }
}

/// ⋮ menu in a panel header: full screen, explore, copy query.
class PanelMenu extends ConsumerWidget {
  const PanelMenu({super.key, required this.panel});
  final PanelDefinition panel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // While editing, the edit overlay owns the panel's corner.
    if (ref.watch(panelDecoratorProvider) != null ||
        FullScreenMarker.isInside(context)) {
      return const SizedBox.shrink();
    }
    final q = panel.query;
    final canExplore =
        q != null &&
        q.kind != SignalKind.events &&
        ref.watch(panelExploreEnabledProvider) &&
        ref.watch(accessCheckerProvider).canAnywhere(Permission.explore);
    final hasQuery = q != null && q.expression.trim().isNotEmpty;

    return PopupMenuButton<String>(
      tooltip: 'Panel options',
      padding: EdgeInsets.zero,
      iconSize: 18,
      icon: const Icon(Icons.more_vert),
      style: IconButton.styleFrom(
        visualDensity: VisualDensity.compact,
        minimumSize: const Size(28, 28),
        padding: EdgeInsets.zero,
      ),
      onSelected: (action) async {
        switch (action) {
          case 'expand':
            await showPanelFullScreen(context, panel);
          case 'explore':
            ref
                .read(exploreRequestProvider.notifier)
                .request(applyTimeRange(q!, ref.read(timeRangeProvider)));
          case 'copy':
            await Clipboard.setData(ClipboardData(text: q!.expression));
            if (context.mounted) {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  const SnackBar(
                    content: Text('Query copied'),
                    duration: Duration(seconds: 2),
                  ),
                );
            }
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: 'expand',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.fullscreen),
            title: Text('View full screen'),
          ),
        ),
        if (canExplore)
          const PopupMenuItem(
            value: 'explore',
            child: ListTile(
              dense: true,
              leading: Icon(Icons.travel_explore),
              title: Text('Explore'),
            ),
          ),
        if (hasQuery)
          const PopupMenuItem(
            value: 'copy',
            child: ListTile(
              dense: true,
              leading: Icon(Icons.copy_outlined),
              title: Text('Copy query'),
            ),
          ),
      ],
    );
  }
}
