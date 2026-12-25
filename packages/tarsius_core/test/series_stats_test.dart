import 'package:tarsius_core/tarsius_core.dart';
import 'package:test/test.dart';

DateTime t(int second) => DateTime.utc(2026, 12, 21, 9, 0, second);

Series series(String name, Map<int, double> points) => Series(
      name: name,
      points: [for (final e in points.entries) DataPoint(t(e.key), e.value)],
    );

void main() {
  group('seriesStats', () {
    test('summarises count, last, min, max and mean', () {
      final s = seriesStats(series('a', {0: 2, 1: 8, 2: 5}));
      expect(s.name, 'a');
      expect(s.count, 3);
      expect(s.last, 5);
      expect(s.min, 2);
      expect(s.max, 8);
      expect(s.avg, closeTo(5, 1e-9));
    });

    test('an empty series has a zero count and no numbers', () {
      final s = seriesStats(series('empty', {}));
      expect(s.count, 0);
      expect(s.last, isNull);
      expect(s.min, isNull);
      expect(s.max, isNull);
      expect(s.avg, isNull);
    });

    test('handles a single point and negative values', () {
      final one = seriesStats(series('one', {0: -4}));
      expect(one.min, -4);
      expect(one.max, -4);
      expect(one.last, -4);
      final mixed = seriesStats(series('m', {0: -3, 1: 3}));
      expect(mixed.avg, closeTo(0, 1e-9));
      expect(mixed.min, -3);
    });

    test('seriesStatsFor keeps the input order', () {
      final all = seriesStatsFor([
        series('b', {0: 1}),
        series('a', {0: 2})
      ]);
      expect(all.map((s) => s.name).toList(), equals(['b', 'a']));
    });
  });

  group('seriesToCsv', () {
    test('one row per distinct timestamp, blank where a series has no point',
        () {
      final csv = seriesToCsv([
        series('a', {0: 1.5, 2: 3.5}),
        series('b', {1: 10.5}),
      ]);
      expect(
        csv,
        'timestamp,a,b\n'
        '2026-12-21T09:00:00.000Z,1.5,\n'
        '2026-12-21T09:00:01.000Z,,10.5\n'
        '2026-12-21T09:00:02.000Z,3.5,\n',
      );
    });

    test('quotes names containing commas, quotes and newlines', () {
      final csv = seriesToCsv([
        series('a,b', {0: 1.5}),
        series('say "hi"', {0: 2.5}),
        series('two\nlines', {0: 3.5}),
      ]);
      expect(
        csv.split('\n').first,
        'timestamp,"a,b","say ""hi""","two',
      );
      expect(csv.contains('lines"'), isTrue);
    });

    test('empty input yields only the header', () {
      expect(seriesToCsv(const []), 'timestamp\n');
    });

    test('timestamps are sorted even when series are given out of order', () {
      final csv = seriesToCsv([
        series('a', {5: 1.5, 1: 2.5})
      ]);
      final rows = csv.trim().split('\n');
      expect(rows[1].startsWith('2026-12-21T09:00:01'), isTrue);
      expect(rows[2].startsWith('2026-12-21T09:00:05'), isTrue);
    });
  });
}
