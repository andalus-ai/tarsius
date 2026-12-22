import 'dashboard_model.dart';
import 'queries.dart';

/// Pure, immutable edit operations on dashboards (used by the editor and tests).

SignalKind kindFor(PanelType type) => switch (type) {
      PanelType.timeSeries ||
      PanelType.stat ||
      PanelType.gauge ||
      PanelType.serviceStatus =>
        SignalKind.metrics,
      PanelType.logStream => SignalKind.logs,
      PanelType.traceList => SignalKind.traces,
      PanelType.eventStream => SignalKind.events,
    };

const _app = 'application="{{application}}",environment="{{environment}}"';

/// A sensible, working starting point for each panel type.
PanelDefinition defaultPanelFor(PanelType type, {String? id}) {
  final pid = id ?? type.name;
  return switch (type) {
    PanelType.timeSeries => PanelDefinition(
        id: pid,
        title: 'New time series',
        type: type,
        colSpan: 6,
        height: 280,
        unit: 'req/s',
        query: const QuerySpec(
          kind: SignalKind.metrics,
          expression:
              'sum by (instance) (rate(http_server_request_duration_seconds_count{$_app}[5m]))',
        ),
      ),
    PanelType.stat => PanelDefinition(
        id: pid,
        title: 'New stat',
        type: type,
        colSpan: 3,
        height: 150,
        unit: 'req/s',
        query: const QuerySpec(
          kind: SignalKind.metrics,
          expression:
              'sum(rate(http_server_request_duration_seconds_count{$_app}[5m]))',
          window: Duration(minutes: 15),
        ),
      ),
    PanelType.gauge => PanelDefinition(
        id: pid,
        title: 'New gauge',
        type: type,
        colSpan: 3,
        height: 170,
        unit: 'percentunit',
        min: 0,
        max: 1,
        warnAt: .7,
        errorAt: .9,
        query: const QuerySpec(
          kind: SignalKind.metrics,
          expression: 'avg(rate(process_cpu_seconds_total{$_app}[5m]))',
          window: Duration(minutes: 15),
        ),
      ),
    PanelType.serviceStatus => PanelDefinition(
        id: pid,
        title: 'Service availability',
        type: type,
        colSpan: 12,
        height: 110,
        query: const QuerySpec(
          kind: SignalKind.metrics,
          expression: 'up{$_app}',
          window: Duration(minutes: 10),
        ),
      ),
    PanelType.logStream => PanelDefinition(
        id: pid,
        title: 'New log stream',
        type: type,
        colSpan: 6,
        height: 320,
        query: const QuerySpec(
          kind: SignalKind.logs,
          expression: '{application="{{application}}"}',
          window: Duration(minutes: 30),
          limit: 60,
        ),
      ),
    PanelType.traceList => PanelDefinition(
        id: pid,
        title: 'New trace list',
        type: type,
        colSpan: 6,
        height: 320,
        query: const QuerySpec(
          kind: SignalKind.traces,
          window: Duration(minutes: 30),
          limit: 15,
        ),
      ),
    PanelType.eventStream => PanelDefinition(
        id: pid,
        title: 'New event stream',
        type: type,
        colSpan: 12,
        height: 300,
        query: const QuerySpec(
          kind: SignalKind.events,
          window: Duration(hours: 1),
          limit: 40,
        ),
      ),
  };
}

String uniquePanelId(DashboardDefinition d, String base) {
  final taken = {for (final p in d.panels) p.id};
  if (!taken.contains(base)) return base;
  var n = 2;
  while (taken.contains('$base-$n')) {
    n++;
  }
  return '$base-$n';
}

DashboardDefinition addPanel(DashboardDefinition d, PanelDefinition p) =>
    d.copyWith(panels: [...d.panels, p.copyWith(id: uniquePanelId(d, p.id))]);

DashboardDefinition replacePanel(DashboardDefinition d, PanelDefinition p) =>
    d.copyWith(panels: [for (final x in d.panels) x.id == p.id ? p : x]);

DashboardDefinition removePanel(DashboardDefinition d, String panelId) =>
    d.copyWith(panels: d.panels.where((p) => p.id != panelId).toList());

/// Moves a panel by [delta] positions in layout order (clamped to the ends).
DashboardDefinition movePanel(
    DashboardDefinition d, String panelId, int delta) {
  final i = d.panels.indexWhere((p) => p.id == panelId);
  if (i < 0) return d;
  final j = (i + delta).clamp(0, d.panels.length - 1).toInt();
  if (j == i) return d;
  final list = [...d.panels];
  list.insert(j, list.removeAt(i));
  return d.copyWith(panels: list);
}

DashboardDefinition duplicatePanel(DashboardDefinition d, String panelId) {
  final i = d.panels.indexWhere((p) => p.id == panelId);
  if (i < 0) return d;
  final source = d.panels[i];
  final copy = source.copyWith(
    id: uniquePanelId(d, '$panelId-copy'),
    title: '${source.title} (copy)',
  );
  return d.copyWith(panels: [...d.panels]..insert(i + 1, copy));
}

/// Human-readable problems; empty means the panel is valid.
List<String> validatePanel(PanelDefinition p) {
  final errors = <String>[];
  if (p.title.trim().isEmpty) errors.add('Title is required.');
  if (p.colSpan < 1 || p.colSpan > 12)
    errors.add('Width must be between 1 and 12 columns.');
  if (p.height < 80 || p.height > 1000)
    errors.add('Height must be between 80 and 1000.');
  final q = p.query;
  if (q == null) {
    errors.add('A query is required.');
  } else {
    final needsExpression =
        q.kind == SignalKind.metrics || q.kind == SignalKind.logs;
    if (needsExpression && q.expression.trim().isEmpty)
      errors.add('Query expression is required.');
    if (q.window < const Duration(minutes: 1))
      errors.add('Time window must be at least 1 minute.');
    if (q.limit < 1 || q.limit > 1000)
      errors.add('Limit must be between 1 and 1000.');
  }
  if (p.min != null && p.max != null && p.min! >= p.max!)
    errors.add('Min must be less than max.');
  if (p.warnAt != null && p.errorAt != null && p.warnAt! > p.errorAt!) {
    errors.add('Warn threshold must not exceed the error threshold.');
  }
  if (p.type == PanelType.gauge && (p.min == null || p.max == null)) {
    errors.add('Gauges need both min and max.');
  }
  return errors;
}
