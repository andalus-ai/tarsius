import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter/material.dart';

import 'chart_scale.dart';
import 'series_alignment.dart';
import 'tenun_line_config.dart';
import 'view_states.dart';

/// Multi-series time-series chart rendered by Tenun.
///
/// Public API is unchanged from the previous in-house painter, so panels and
/// explorers did not need to change. Tenun's Y axis always starts at 0, so
/// [minY] is accepted for API compatibility but ignored.
class TimeSeriesChart extends StatelessWidget {
  const TimeSeriesChart({
    super.key,
    required this.series,
    this.unit = '',
    this.minY,
    this.maxY,
    this.colorIndexes,
  });

  final List<Series> series;
  final String unit;
  final double? minY;
  final double? maxY;

  /// Palette index per series. Pass the original indexes when some series are
  /// filtered out so each keeps its colour (the legend and table stay in sync).
  final List<int>? colorIndexes;

  @override
  Widget build(BuildContext context) {
    final aligned = alignSeries(series);
    if (aligned.isEmpty) return const EmptyView();

    final maxAbs = aligned.values
        .expand((v) => v)
        .fold<double>(0, (m, v) => v.abs() > m ? v.abs() : m);
    final scale = chooseScale(maxY ?? maxAbs, unit);
    final config = buildTenunLineConfig(
      context: context,
      series: series,
      aligned: aligned,
      scale: scale,
      maxY: maxY,
      colorIndexes: colorIndexes,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (scale.caption != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              scale.caption!,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
        // Keyed on the data shape so Tenun rebuilds cleanly when series change.
        Expanded(
          child: KeyedSubtree(
            key: ValueKey(
              '${Object.hashAll(series.map((s) => s.name))}:${aligned.times.length}',
            ),
            child: config.buildChart(),
          ),
        ),
      ],
    );
  }
}
