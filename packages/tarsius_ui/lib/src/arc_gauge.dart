import 'package:flutter/material.dart';
import 'package:tenun/charts/gauge/gauge_config.dart';
import 'package:tenun_core/tenun_core.dart' as tn;

import 'status_badge.dart';

/// Gauge rendered by Tenun; higher is worse. Threshold bands are derived from
/// [warnAt] / [errorAt]. `percentunit` (0..1) is displayed as 0..100 %.
class ArcGauge extends StatelessWidget {
  const ArcGauge({
    super.key,
    required this.value,
    this.min = 0,
    this.max = 1,
    this.unit = '',
    this.warnAt,
    this.errorAt,
  });

  final double value;
  final double min;
  final double max;
  final String unit;
  final double? warnAt;
  final double? errorAt;

  List<GaugeBand> _bands(BuildContext context, double k, double lo, double hi) {
    final ok = toneColor(context, StatusTone.ok);
    final warn = toneColor(context, StatusTone.warn);
    final err = toneColor(context, StatusTone.error);
    final w = warnAt == null ? null : (warnAt! * k).clamp(lo, hi).toDouble();
    final e = errorAt == null ? null : (errorAt! * k).clamp(lo, hi).toDouble();
    if (w != null && e != null) {
      return [
        GaugeBand(from: lo, to: w, color: ok),
        GaugeBand(from: w, to: e, color: warn),
        GaugeBand(from: e, to: hi, color: err),
      ];
    }
    if (w != null) {
      return [
        GaugeBand(from: lo, to: w, color: ok),
        GaugeBand(from: w, to: hi, color: warn),
      ];
    }
    if (e != null) {
      return [
        GaugeBand(from: lo, to: e, color: ok),
        GaugeBand(from: e, to: hi, color: err),
      ];
    }
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    final percent = unit == 'percentunit';
    final k = percent ? 100.0 : 1.0;
    final lo = min * k;
    final hi = max * k;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final config = GaugeChartConfig(
      value: (value * k).clamp(lo, hi).toDouble(),
      min: lo,
      max: hi,
      unit: percent ? '%' : (unit.isEmpty ? null : unit),
      bands: _bands(context, k, lo, hi),
      theme: dark ? tn.ChartTheme.dark : tn.ChartTheme.light,
    );
    return SizedBox.expand(child: config.buildChart());
  }
}
