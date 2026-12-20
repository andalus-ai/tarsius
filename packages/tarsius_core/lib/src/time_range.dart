class TimeRange {
  const TimeRange({required this.from, required this.to});

  factory TimeRange.last(Duration window, {DateTime? now}) {
    final end = now ?? DateTime.now();
    return TimeRange(from: end.subtract(window), to: end);
  }

  final DateTime from;
  final DateTime to;

  Duration get duration => to.difference(from);
}
