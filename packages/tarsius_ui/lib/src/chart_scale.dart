import 'dart:math' as math;

import 'formatters.dart';

/// Tenun's line chart draws a 0..max Y axis with integer labels, so raw
/// values such as 0.18 s or 0.0042 would all read "0". We therefore rescale
/// the data into a readable range and describe the transformation in a caption.
class ChartScale {
  const ChartScale({required this.factor, this.caption});

  /// Multiplier applied to every value before it is handed to Tenun.
  final double factor;

  /// Human description of the displayed unit (e.g. `ms`, `%`, `×0.1 req/s`).
  final String? caption;

  static const identity = ChartScale(factor: 1);
}

ChartScale chooseScale(double maxAbs, String unit) {
  if (unit == 'percentunit') return const ChartScale(factor: 100, caption: '%');
  if (!maxAbs.isFinite || maxAbs <= 0) {
    return ChartScale(factor: 1, caption: unit.isEmpty ? null : unit);
  }
  final suffix = unit.isEmpty ? '' : unit;

  if (unit == 's' && maxAbs < 1) {
    return maxAbs < 0.001
        ? const ChartScale(factor: 1e6, caption: 'µs')
        : const ChartScale(factor: 1e3, caption: 'ms');
  }
  if (maxAbs >= 1e9) return ChartScale(factor: 1e-9, caption: 'B $suffix'.trim());
  if (maxAbs >= 1e6) return ChartScale(factor: 1e-6, caption: 'M $suffix'.trim());
  if (maxAbs >= 1e4) return ChartScale(factor: 1e-3, caption: 'k $suffix'.trim());
  if (maxAbs >= 10) return ChartScale(factor: 1, caption: unit.isEmpty ? null : unit);

  // Small values: lift into [10, 10000) so integer axis labels stay distinct.
  final exp = math.min(9, (math.log(10 / maxAbs) / math.ln10).ceil());
  final factor = math.pow(10, exp).toDouble();
  if (exp == 3) return ChartScale(factor: factor, caption: 'm$suffix');
  if (exp == 6) return ChartScale(factor: factor, caption: 'µ$suffix');
  return ChartScale(
      factor: factor, caption: '$suffix ×${formatNumber(1 / factor)}'.trim());
}
