import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'metric_panels.dart';
import 'signal_panels.dart';

typedef PanelBuilder = Widget Function(
  BuildContext context,
  PanelDefinition panel,
);

final Map<PanelType, PanelBuilder> defaultPanelBuilders = {
  PanelType.timeSeries: (c, p) => TimeSeriesPanel(panel: p),
  PanelType.stat: (c, p) => StatPanel(panel: p),
  PanelType.gauge: (c, p) => GaugePanel(panel: p),
  PanelType.serviceStatus: (c, p) => ServiceStatusPanel(panel: p),
  PanelType.logStream: (c, p) => LogStreamPanel(panel: p),
  PanelType.traceList: (c, p) => TraceListPanel(panel: p),
  PanelType.eventStream: (c, p) => EventStreamPanel(panel: p),
};

/// Override this provider to add or replace panel renderers.
final panelBuildersProvider = Provider<Map<PanelType, PanelBuilder>>(
  (ref) => defaultPanelBuilders,
);
