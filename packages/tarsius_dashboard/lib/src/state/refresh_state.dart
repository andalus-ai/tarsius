import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

class RefreshIntervalNotifier extends Notifier<Duration> {
  RefreshIntervalNotifier([Duration? initial])
    : _initial = initial ?? const Duration(seconds: 30);
  final Duration _initial;

  @override
  Duration build() => _initial;

  void set(Duration interval) => state = interval;
}

final refreshIntervalProvider =
    NotifierProvider<RefreshIntervalNotifier, Duration>(
      RefreshIntervalNotifier.new,
    );

/// When the data was last asked to refresh (shown as "Updated hh:mm:ss").
class RefreshedAtNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => DateTime.now();
  void touch() => state = DateTime.now();
}

final refreshedAtProvider = NotifierProvider<RefreshedAtNotifier, DateTime>(
  RefreshedAtNotifier.new,
);

/// Counter that increments on every auto/manual refresh. Query providers
/// watch it, so bumping it re-runs every visible query.
class RefreshTicker extends Notifier<int> {
  Timer? _timer;

  @override
  int build() {
    final interval = ref.watch(refreshIntervalProvider);
    ref.onDispose(() => _timer?.cancel());
    _timer?.cancel();
    if (interval > Duration.zero) {
      _timer = Timer.periodic(interval, (_) => bump());
    }
    return 0;
  }

  void bump() {
    state++;
    ref.read(refreshedAtProvider.notifier).touch();
  }
}

final refreshTickProvider = NotifierProvider<RefreshTicker, int>(
  RefreshTicker.new,
);
