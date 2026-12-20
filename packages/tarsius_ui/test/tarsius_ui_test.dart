import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_ui/tarsius_ui.dart';

import '../lib/tarsius_ui.dart';

DateTime t(int sec) =>
    DateTime.utc(2026, 12, 20, 12, 0, 0).add(Duration(seconds: sec));

void main() {
  group('chooseScale', () {
    test('rescales sub-second durations to ms / µs', () {
      expect(chooseScale(.18, 's').factor, 1000);
      expect(chooseScale(.18, 's').caption, 'ms');
      expect(chooseScale(.0004, 's').caption, 'µs');
    });

    test('ratios become percent', () {
      expect(chooseScale(.5, 'percentunit').factor, 100);
      expect(chooseScale(.5, 'percentunit').caption, '%');
    });

    test('big numbers get SI suffixes and mid-range values stay as is', () {
      expect(chooseScale(25000, 'req/s').caption, 'k req/s');
      expect(chooseScale(4e6, '').caption, 'M');
      expect(chooseScale(120, 'req/s').factor, 1);
    });

    test('small values are lifted so integer axis labels stay distinct', () {
      final s = chooseScale(3.2, 'req/s');
      expect(3.2 * s.factor, inInclusiveRange(10, 10000));
      expect(s.caption, contains('req/s'));
      expect(chooseScale(0, 'x').factor, 1);
    });
  });

  group('alignSeries', () {
    test('merges timestamps and carries the last value forward', () {
      final a = Series(
        name: 'a',
        points: [DataPoint(t(0), 1), DataPoint(t(20), 3)],
      );
      final b = Series(name: 'b', points: [DataPoint(t(10), 10)]);
      final r = alignSeries([a, b]);
      expect(r.times.length, 3);
      expect(r.values[0], [1, 1, 3]);
      expect(r.values[1], [
        10,
        10,
        10,
      ], reason: 'before its first point a series uses its first value');
    });

    test('down-samples to maxPoints but keeps both ends', () {
      final s = Series(
        name: 's',
        points: [for (var i = 0; i < 1000; i++) DataPoint(t(i), i.toDouble())],
      );
      final r = alignSeries([s], maxPoints: 100);
      expect(r.times.length, 100);
      expect(r.times.first, t(0));
      expect(r.times.last, s.points.last.time);
      expect(r.values.single.length, 100);
    });

    test('empty input is empty', () {
      expect(alignSeries(const []).isEmpty, isTrue);
    });
  });

  test('trendCaption direction, rounding and missing baseline', () {
    const w = Duration(minutes: 15);
    expect(trendCaption(100, 112.4, w), '▲ 12.4% vs 15m ago');
    expect(trendCaption(100, 80, w), '▼ 20.0% vs 15m ago');
    expect(trendCaption(10, 10, w), 'no change vs 15m ago');
    expect(trendCaption(0, 5, w), isNull);
  });

  test('formatWindow', () {
    expect(formatWindow(const Duration(seconds: 45)), '45s');
    expect(formatWindow(const Duration(minutes: 90)), '90m');
    expect(formatWindow(const Duration(hours: 6)), '6h');
  });

  testWidgets('StatTile shows value, unit and trend caption', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 240,
            height: 140,
            child: StatTile(
              value: 112.4,
              unit: 'req/s',
              caption: '▲ 12.4% vs 15m ago',
            ),
          ),
        ),
      ),
    );
    expect(find.text('112 req/s'), findsOneWidget);
    expect(find.text('▲ 12.4% vs 15m ago'), findsOneWidget);
  });
}
