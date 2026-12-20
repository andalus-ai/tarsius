/// Nanosecond timestamps exceed 2^53, so they are handled as strings to stay
/// exact on Flutter web.
DateTime nanosToDateTime(String nanos) {
  final micros = nanos.length > 3
      ? int.parse(nanos.substring(0, nanos.length - 3))
      : 0;
  return DateTime.fromMicrosecondsSinceEpoch(micros);
}

String toNanos(DateTime t) => '${t.microsecondsSinceEpoch}000';

String toEpochSeconds(DateTime t) =>
    (t.millisecondsSinceEpoch / 1000).toStringAsFixed(3);
