import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarsius_console/features/explorer/add_to_dashboard.dart';
import 'package:tarsius_console/features/explorer/metrics_explorer_page.dart';
import 'package:tarsius_console/features/explorer/query_history.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';

void main() {
  group('queryHistoryProvider', () {
    ProviderContainer make() {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      return c;
    }

    test('keeps newest first without duplicates', () {
      final c = make();
      final n = c.read(queryHistoryProvider(SignalKind.metrics).notifier);
      n
        ..add('a')
        ..add('b')
        ..add('a');
      expect(c.read(queryHistoryProvider(SignalKind.metrics)), ['a', 'b']);
    });

    test('ignores blank queries and trims', () {
      final c = make();
      final n = c.read(queryHistoryProvider(SignalKind.logs).notifier);
      n
        ..add('   ')
        ..add('')
        ..add('  x  ');
      expect(c.read(queryHistoryProvider(SignalKind.logs)), ['x']);
    });

    test('is capped', () {
      final c = make();
      final n = c.read(queryHistoryProvider(SignalKind.metrics).notifier);
      for (var i = 0; i < 25; i++) {
        n.add('q$i');
      }
      final h = c.read(queryHistoryProvider(SignalKind.metrics));
      expect(h.length, QueryHistoryNotifier.maxEntries);
      expect(h.first, 'q24');
    });

    test('each explorer has its own history', () {
      final c = make();
      c.read(queryHistoryProvider(SignalKind.metrics).notifier).add('m');
      expect(c.read(queryHistoryProvider(SignalKind.logs)), isEmpty);
    });
  });

  group('suggestedPanelTitle', () {
    test('collapses whitespace and shortens long queries', () {
      expect(suggestedPanelTitle('up\n  {a="b"}', 'x'), 'up {a="b"}');
      final long = suggestedPanelTitle('a' * 100, 'x');
      expect(long.length, 48);
      expect(long.endsWith('…'), isTrue);
    });

    test('falls back when empty', () {
      expect(suggestedPanelTitle('  ', 'Metrics'), 'Metrics');
    });
  });

  group('metrics explorer page', () {
    Future<void> pump(
      WidgetTester tester, {
      List<Override> overrides = const [],
    }) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            refreshIntervalProvider.overrideWith(
              () => RefreshIntervalNotifier(Duration.zero),
            ),
            ...overrides,
          ],
          child: const MaterialApp(home: Scaffold(body: MetricsExplorerPage())),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('offers Add to dashboard to people who can edit', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Add to dashboard'), findsOneWidget);
    });

    testWidgets('hides Add to dashboard without write permission', (
      tester,
    ) async {
      await pump(
        tester,
        overrides: [
          accessCheckerProvider.overrideWithValue(const DenyAllAccess()),
        ],
      );
      expect(find.text('Add to dashboard'), findsNothing);
    });

    testWidgets('remembers a run in the recent-queries menu', (tester) async {
      await pump(tester);
      expect(find.byTooltip('No recent queries yet'), findsOneWidget);
      await tester.tap(find.text('Run'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Recent queries'), findsOneWidget);
    });
  });
}
