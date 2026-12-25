import 'package:tarsius_core/tarsius_core.dart' as tarsius;
import 'package:flutter/material.dart';
import 'package:tenun/charts/line/line.dart';
import 'package:tenun_core/tenun_core.dart' as tn;

import 'chart_scale.dart';
import 'formatters.dart';
import 'palette.dart';
import 'series_alignment.dart';

/// Adapter from TARSIUS series to a Tenun [LineChartConfig]. Keeps every Tenun
/// type out of the rest of the platform so the chart backend stays swappable.
LineChartConfig buildTenunLineConfig({
  required BuildContext context,
  required List<tarsius.Series> series,
  required AlignedSeries aligned,
  required ChartScale scale,
  double? maxY,
  List<int>? colorIndexes,
}) {
  final scheme = Theme.of(context).colorScheme;
  final dark = Theme.of(context).brightness == Brightness.dark;
  final labelHex = colorToHex(scheme.onSurfaceVariant);
  final span = aligned.span;

  return LineChartConfig(
    series: [
      for (var i = 0; i < series.length; i++)
        tn.Series(
          type: tn.ChartType.line,
          name: series[i].name,
          data: [for (final v in aligned.values[i]) v * scale.factor],
          color: seriesColor(
            colorIndexes != null && i < colorIndexes.length
                ? colorIndexes[i]
                : i,
          ),
          width: 1.8,
        ),
    ],
    xAxis: tn.XYAxis(
      type: tn.AxisType.category,
      data: [for (final t in aligned.times) formatAxisTime(t, span)],
      color: labelHex,
      fontSize: 10,
    ),
    maxY: maxY == null ? null : maxY * scale.factor,
    showDots: aligned.times.length <= 40,
    dotSize: 3,
    curveSmoothness: 0,
    tooltip: tn.ChartTooltip(
      trigger: tn.TooltipTrigger.axis,
      precision: 2,
      backgroundColor: colorToHex(scheme.surfaceContainerHigh),
      borderColor: colorToHex(scheme.outlineVariant),
      textColor: colorToHex(scheme.onSurface),
    ),
    legend: series.length > 1 ? tn.ChartLegend(show: true) : null,
    grid: tn.GridData(
      horizontalColor: colorToHex(scheme.outlineVariant),
      showVerticalLines: false,
    ),
    theme: dark ? tn.ChartTheme.dark : tn.ChartTheme.light,
  );
}
