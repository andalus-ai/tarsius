import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'panel_menu.dart';

class PanelFrame extends StatelessWidget {
  const PanelFrame({super.key, required this.panel, required this.child});
  final PanelDefinition panel;
  final Widget child;

  @override
  Widget build(BuildContext context) => TarsiusCard(
    title: panel.title,
    trailing: PanelMenu(panel: panel),
    child: child,
  );
}

class MissingQueryPanel extends StatelessWidget {
  const MissingQueryPanel({super.key, required this.panel});
  final PanelDefinition panel;

  @override
  Widget build(BuildContext context) => PanelFrame(
    panel: panel,
    child: const EmptyView(message: 'No query configured'),
  );
}
