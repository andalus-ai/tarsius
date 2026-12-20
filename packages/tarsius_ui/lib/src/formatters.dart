import 'dart:ui' show Color;

String formatNumber(double v) {
  final a = v.abs();
  if (a >= 1e9) return '${(v / 1e9).toStringAsFixed(2)}B';
  if (a >= 1e6) return '${(v / 1e6).toStringAsFixed(2)}M';
  if (a >= 1e3) return '${(v / 1e3).toStringAsFixed(2)}k';
  if (a >= 100) return v.toStringAsFixed(0);
  if (a >= 1) return v.toStringAsFixed(2);
  if (a == 0) return '0';
  return v.toStringAsPrecision(3);
}

/// `percentunit` renders a 0..1 ratio as a percentage.
String formatValue(double v, String unit) {
  if (unit == 'percentunit') return '${(v * 100).toStringAsFixed(1)}%';
  if (unit.isEmpty) return formatNumber(v);
  return '${formatNumber(v)} $unit';
}

String formatClock(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  final l = t.toLocal();
  return '${two(l.hour)}:${two(l.minute)}:${two(l.second)}';
}

String formatDuration(Duration d) {
  if (d.inMilliseconds < 1000) return '${d.inMilliseconds} ms';
  return '${(d.inMilliseconds / 1000).toStringAsFixed(2)} s';
}

/// Axis label for a category-axis time tick; precision follows the span.
String formatAxisTime(DateTime t, Duration span) {
  String two(int n) => n.toString().padLeft(2, '0');
  final l = t.toLocal();
  if (span >= const Duration(hours: 36)) {
    return '${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
  }
  if (span >= const Duration(minutes: 30))
    return '${two(l.hour)}:${two(l.minute)}';
  return formatClock(t);
}

/// `#RRGGBB` for Tenun's string-based colour options.
String colorToHex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// Compact window label: `30s`, `15m`, `6h`.
String formatWindow(Duration d) {
  if (d.inHours >= 1 && d.inMinutes % 60 == 0) return '${d.inHours}h';
  if (d.inMinutes >= 1) return '${d.inMinutes}m';
  return '${d.inSeconds}s';
}

/// "▲ 12.4% vs 15m ago", or null when the baseline is zero (no meaningful ratio).
String? trendCaption(double first, double last, Duration window) {
  if (first.abs() < 1e-9 || !first.isFinite || !last.isFinite) return null;
  final pct = (last - first) / first.abs() * 100;
  final label = formatWindow(window);
  if (pct.abs() < 0.05) return 'no change vs $label ago';
  return '${pct > 0 ? '▲' : '▼'} ${pct.abs().toStringAsFixed(1)}% vs $label ago';
}
