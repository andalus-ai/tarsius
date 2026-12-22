import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef PanelDecorator =
    Widget Function(
      BuildContext context,
      DashboardDefinition dashboard,
      PanelDefinition panel,
      Widget child,
    );

/// Optional wrapper applied around every panel by [DashboardView]. The editor
/// overrides it to draw edit controls; embeds leave it null.
final panelDecoratorProvider = Provider<PanelDecorator?>((ref) => null);
