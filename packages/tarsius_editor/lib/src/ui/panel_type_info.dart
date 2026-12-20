import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter/material.dart';

extension PanelTypeInfo on PanelType {
  String get label => switch (this) {
    PanelType.timeSeries => 'Time series',
    PanelType.stat => 'Stat',
    PanelType.gauge => 'Gauge',
    PanelType.serviceStatus => 'Service status',
    PanelType.logStream => 'Log stream',
    PanelType.traceList => 'Trace list',
    PanelType.eventStream => 'Event stream',
  };

  String get description => switch (this) {
    PanelType.timeSeries => 'Line chart of one or more metric series',
    PanelType.stat => 'One big number, coloured by thresholds',
    PanelType.gauge => 'Value against a range with warning bands',
    PanelType.serviceStatus => 'Up/down badge per series (e.g. up{…})',
    PanelType.logStream => 'Recent log lines from a log provider',
    PanelType.traceList => 'Recent traces, optionally for one service',
    PanelType.eventStream => 'Recent operational events by type',
  };

  IconData get icon => switch (this) {
    PanelType.timeSeries => Icons.show_chart,
    PanelType.stat => Icons.pin,
    PanelType.gauge => Icons.speed,
    PanelType.serviceStatus => Icons.health_and_safety_outlined,
    PanelType.logStream => Icons.subject,
    PanelType.traceList => Icons.account_tree_outlined,
    PanelType.eventStream => Icons.event_note,
  };

  /// Query field caption for this panel's signal.
  String get expressionLabel => switch (this) {
    PanelType.logStream => 'LogQL selector',
    PanelType.traceList => 'Service name (empty = all)',
    PanelType.eventStream => 'Event type, e.g. workflow.* (empty = all)',
    _ => 'Metrics query (PromQL, or count(type{…}) for ops-events)',
  };
}
