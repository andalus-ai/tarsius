import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../panels/panel_decorator.dart';
import '../panels/panel_registry.dart';

/// Lays panels out on a 12-column grid; collapses to one column when narrow.
class DashboardView extends ConsumerWidget {
  const DashboardView({super.key, required this.definition});
  final DashboardDefinition definition;

  static const _gap = 12.0;

  Widget _decorated(
    BuildContext context,
    PanelDecorator? decorate,
    PanelDefinition p,
    Widget child,
  ) => decorate == null ? child : decorate(context, definition, p, child);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final builders = ref.watch(panelBuildersProvider);
    final decorate = ref.watch(panelDecoratorProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          final narrow = w < 720;
          final colW = (w - _gap * 11) / 12;
          return Wrap(
            spacing: _gap,
            runSpacing: _gap,
            children: [
              for (final p in definition.panels)
                SizedBox(
                  width: narrow
                      ? w
                      : colW * p.colSpan.clamp(1, 12) +
                            _gap * (p.colSpan.clamp(1, 12) - 1),
                  height: p.height,
                  child: _decorated(
                    context,
                    decorate,
                    p,
                    builders[p.type]?.call(context, p) ??
                        TarsiusCard(
                          title: p.title,
                          child: const EmptyView(
                            message: 'Unsupported panel type',
                          ),
                        ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
