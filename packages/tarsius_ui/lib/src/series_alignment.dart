import 'package:tarsius_core/tarsius_core.dart';

/// Series resampled onto one shared time grid, which is what Tenun's
/// category-axis line chart requires (one label per index, equal lengths).
class AlignedSeries {
  const AlignedSeries({required this.times, required this.values});

  final List<DateTime> times;

  /// `values[i]` belongs to input series `i` and has `times.length` entries.
  final List<List<double>> values;

  bool get isEmpty => times.isEmpty;

  Duration get span =>
      times.length < 2 ? Duration.zero : times.last.difference(times.first);
}

/// Builds the union of all timestamps (down-sampled to [maxPoints]) and
/// samples every series on it using last-observation-carried-forward.
AlignedSeries alignSeries(List<Series> series, {int maxPoints = 240}) {
  final stamps = <int>{
    for (final s in series)
      for (final p in s.points) p.time.millisecondsSinceEpoch,
  }.toList()..sort();
  if (stamps.isEmpty) return const AlignedSeries(times: [], values: []);

  var grid = stamps;
  if (stamps.length > maxPoints) {
    grid = [
      for (var i = 0; i < maxPoints; i++)
        stamps[(i * (stamps.length - 1) / (maxPoints - 1)).round()],
    ];
  }

  final values = <List<double>>[];
  for (final s in series) {
    final pts = s.points;
    final out = List<double>.filled(grid.length, 0);
    if (pts.isEmpty) {
      values.add(out);
      continue;
    }
    var j = 0;
    for (var i = 0; i < grid.length; i++) {
      while (j + 1 < pts.length &&
          pts[j + 1].time.millisecondsSinceEpoch <= grid[i]) {
        j++;
      }
      out[i] = pts[j].value;
    }
    values.add(out);
  }
  return AlignedSeries(
    times: grid.map(DateTime.fromMillisecondsSinceEpoch).toList(),
    values: values,
  );
}
