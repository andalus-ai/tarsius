import 'dart:math' as math;

import 'package:tarsius_core/tarsius_core.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Dashboard-wide time range; null keeps each panel's own window.
class TimeRangeNotifier extends Notifier<Duration?> {
  @override
  Duration? build() => null;
  void set(Duration? range) => state = range;
}

final timeRangeProvider = NotifierProvider<TimeRangeNotifier, Duration?>(
  TimeRangeNotifier.new,
);

const timeRangeChoices = <Duration>[
  Duration(minutes: 15),
  Duration(hours: 1),
  Duration(hours: 6),
  Duration(hours: 24),
];

/// Applies the dashboard-wide range to a panel query: the window becomes
/// [range] and the resolution coarsens (≈120 points, multiples of 15 s) so
/// longer ranges stay fast and legible. A null range leaves the query alone.
QuerySpec applyTimeRange(QuerySpec q, Duration? range) {
  if (range == null) return q;
  final ideal = ((range.inSeconds / 120) / 15).ceil() * 15;
  final seconds = math.max(q.step.inSeconds, math.max(15, ideal));
  return q.copyWith(
    window: range,
    step: Duration(seconds: seconds),
  );
}

class ThemeModeNotifier extends Notifier<ThemeMode> {
  ThemeModeNotifier([ThemeMode? initial])
    : _initial = initial ?? ThemeMode.system;
  final ThemeMode _initial;

  @override
  ThemeMode build() => _initial;
  void set(ThemeMode mode) => state = mode;
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// A panel asked to continue in an explorer ("Explore" in the panel menu).
class ExploreRequest {
  const ExploreRequest(this.spec, this.serial);
  final QuerySpec spec;
  final int serial;
}

class ExploreRequestNotifier extends Notifier<ExploreRequest?> {
  int _serial = 0;

  @override
  ExploreRequest? build() => null;
  void request(QuerySpec spec) => state = ExploreRequest(spec, ++_serial);
  void consume() => state = null;
}

final exploreRequestProvider =
    NotifierProvider<ExploreRequestNotifier, ExploreRequest?>(
      ExploreRequestNotifier.new,
    );

/// True only in hosts that actually have explorers (the console); embeds don't.
final panelExploreEnabledProvider = Provider<bool>((ref) => false);
