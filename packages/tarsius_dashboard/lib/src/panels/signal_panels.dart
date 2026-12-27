import 'package:tarsius_core/tarsius_core.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/ui_prefs_state.dart';
import 'panel_frame.dart';
import 'query_views.dart';

/// Shared shell for list-style panels: applies the dashboard-wide time range.
class _ListPanel extends ConsumerWidget {
  const _ListPanel({required this.panel, required this.builder});
  final PanelDefinition panel;
  final Widget Function(QuerySpec spec) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = panel.query;
    if (q == null) return MissingQueryPanel(panel: panel);
    return PanelFrame(
      panel: panel,
      child: builder(applyTimeRange(q, ref.watch(timeRangeProvider))),
    );
  }
}

class LogStreamPanel extends StatelessWidget {
  const LogStreamPanel({super.key, required this.panel});
  final PanelDefinition panel;

  @override
  Widget build(BuildContext context) => _ListPanel(
    panel: panel,
    builder: (spec) => LogListView(spec: spec),
  );
}

class EventStreamPanel extends StatelessWidget {
  const EventStreamPanel({super.key, required this.panel});
  final PanelDefinition panel;

  @override
  Widget build(BuildContext context) => _ListPanel(
    panel: panel,
    builder: (spec) => EventListView(spec: spec),
  );
}

class TraceListPanel extends StatelessWidget {
  const TraceListPanel({super.key, required this.panel});
  final PanelDefinition panel;

  @override
  Widget build(BuildContext context) => _ListPanel(
    panel: panel,
    builder: (spec) => TraceListView(spec: spec),
  );
}
