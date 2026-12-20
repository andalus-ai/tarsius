import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter/material.dart';

import 'panel_frame.dart';
import 'query_views.dart';

class LogStreamPanel extends StatelessWidget {
  const LogStreamPanel({super.key, required this.panel});
  final PanelDefinition panel;

  @override
  Widget build(BuildContext context) {
    final q = panel.query;
    if (q == null) return MissingQueryPanel(panel: panel);
    return PanelFrame(
      panel: panel,
      child: LogListView(spec: q),
    );
  }
}

class EventStreamPanel extends StatelessWidget {
  const EventStreamPanel({super.key, required this.panel});
  final PanelDefinition panel;

  @override
  Widget build(BuildContext context) {
    final q = panel.query;
    if (q == null) return MissingQueryPanel(panel: panel);
    return PanelFrame(
      panel: panel,
      child: EventListView(spec: q),
    );
  }
}

class TraceListPanel extends StatelessWidget {
  const TraceListPanel({super.key, required this.panel});
  final PanelDefinition panel;

  @override
  Widget build(BuildContext context) {
    final q = panel.query;
    if (q == null) return MissingQueryPanel(panel: panel);
    return PanelFrame(
      panel: panel,
      child: TraceListView(spec: q),
    );
  }
}
