import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/query_state.dart';
import 'panel_frame.dart';
import 'query_views.dart';

class TimeSeriesPanel extends StatelessWidget {
  const TimeSeriesPanel({super.key, required this.panel});
  final PanelDefinition panel;

  @override
  Widget build(BuildContext context) {
    final q = panel.query;
    if (q == null) return MissingQueryPanel(panel: panel);
    return PanelFrame(
      panel: panel,
      child: MetricsChartView(
        spec: q,
        unit: panel.unit,
        minY: panel.min,
        maxY: panel.max,
      ),
    );
  }
}

/// Aggregates the latest value of every series: sum for rates and counts,
/// mean for ratios (`percentunit`).
double aggregateLatest(List<Series> series, String unit) {
  final values = series.map((s) => s.latest).whereType<double>().toList();
  if (values.isEmpty) return 0;
  final sum = values.fold<double>(0, (a, b) => a + b);
  return unit == 'percentunit' ? sum / values.length : sum;
}

StatusTone thresholdTone(double v, double? warnAt, double? errorAt) {
  if (errorAt != null && v >= errorAt) return StatusTone.error;
  if (warnAt != null && v >= warnAt) return StatusTone.warn;
  return StatusTone.neutral;
}

class StatPanel extends ConsumerWidget {
  const StatPanel({super.key, required this.panel});
  final PanelDefinition panel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = panel.query;
    if (q == null) return MissingQueryPanel(panel: panel);
    return PanelFrame(
      panel: panel,
      child: AsyncBody<MetricsResult>(
        value: ref.watch(metricsResultProvider(q)),
        isEmpty: (r) => r.isEmpty,
        onRetry: () => ref.invalidate(metricsResultProvider(q)),
        builder: (r) {
          final v = aggregateLatest(r.series, panel.unit);
          return StatTile(
            value: v,
            unit: panel.unit,
            tone: thresholdTone(v, panel.warnAt, panel.errorAt),
          );
        },
      ),
    );
  }
}

class GaugePanel extends ConsumerWidget {
  const GaugePanel({super.key, required this.panel});
  final PanelDefinition panel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = panel.query;
    if (q == null) return MissingQueryPanel(panel: panel);
    return PanelFrame(
      panel: panel,
      child: AsyncBody<MetricsResult>(
        value: ref.watch(metricsResultProvider(q)),
        isEmpty: (r) => r.isEmpty,
        onRetry: () => ref.invalidate(metricsResultProvider(q)),
        builder: (r) => ArcGauge(
          value: aggregateLatest(r.series, 'percentunit'),
          min: panel.min ?? 0,
          max: panel.max ?? 1,
          unit: panel.unit,
          warnAt: panel.warnAt,
          errorAt: panel.errorAt,
        ),
      ),
    );
  }
}

class ServiceStatusPanel extends ConsumerWidget {
  const ServiceStatusPanel({super.key, required this.panel});
  final PanelDefinition panel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = panel.query;
    if (q == null) return MissingQueryPanel(panel: panel);
    return PanelFrame(
      panel: panel,
      child: AsyncBody<MetricsResult>(
        value: ref.watch(metricsResultProvider(q)),
        isEmpty: (r) => r.series.isEmpty,
        onRetry: () => ref.invalidate(metricsResultProvider(q)),
        builder: (r) => SingleChildScrollView(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in r.series)
                StatusBadge(
                  label: s.name,
                  tone: (s.latest ?? 0) >= .5
                      ? StatusTone.ok
                      : StatusTone.error,
                  tooltip: (s.latest ?? 0) >= .5 ? 'up' : 'down',
                ),
            ],
          ),
        ),
      ),
    );
  }
}
