// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/src/panels/panel_frame.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_ui/tarsius_ui.dart';

const _query = QuerySpec(
  kind: SignalKind.metrics,
  expression: 'up',
  window: Duration(minutes: 15),
  step: Duration(seconds: 30),
);

const _panel = PanelDefinition(
  id: 'p',
  title: 'Availability',
  type: PanelType.stat,
  query: _query,
);

Widget host(
  Widget child, {
  List<Override> overrides = const [],
  Size size = const Size(320, 220),
}) => ProviderScope(
  overrides: [
    // No periodic timers, so widget tests finish cleanly.
    refreshIntervalProvider.overrideWith(
      () => RefreshIntervalNotifier(Duration.zero),
    ),
    ...overrides,
  ],
  child: MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(width: size.width, height: size.height, child: child),
      ),
    ),
  ),
);

ProviderContainer containerOf(WidgetTester tester, Type type) =>
    ProviderScope.containerOf(tester.element(find.byType(type)));

void main() {
  group('applyTimeRange', () {
    test('null range leaves the query untouched', () {
      expect(identical(applyTimeRange(_query, null), _query), isTrue);
    });

    test('longer ranges coarsen the step but never refine it', () {
      final day = applyTimeRange(_query, const Duration(hours: 24));
      expect(day.window, const Duration(hours: 24));
      expect(day.step, const Duration(seconds: 720));
      expect(
        applyTimeRange(_query, const Duration(minutes: 15)).step,
        const Duration(seconds: 30),
      );
    });

    test('labels', () {
      expect(timeRangeLabel(null), 'Panel default');
      expect(timeRangeLabel(const Duration(hours: 1)), 'Last 1h');
    });
  });

  test('explore requests carry a serial and are consumed once', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(c.read(exploreRequestProvider), isNull);
    c.read(exploreRequestProvider.notifier).request(_query);
    final first = c.read(exploreRequestProvider)!;
    c.read(exploreRequestProvider.notifier).request(_query);
    expect(c.read(exploreRequestProvider)!.serial, greaterThan(first.serial));
    c.read(exploreRequestProvider.notifier).consume();
    expect(c.read(exploreRequestProvider), isNull);
  });

  test('theme mode defaults to system and can be switched', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(c.read(themeModeProvider), ThemeMode.system);
    c.read(themeModeProvider.notifier).set(ThemeMode.dark);
    expect(c.read(themeModeProvider), ThemeMode.dark);
  });

  testWidgets('time range picker updates the dashboard-wide range', (
    tester,
  ) async {
    await tester.pumpWidget(host(const TimeRangePicker()));
    expect(find.text('Panel default'), findsOneWidget);
    await tester.tap(find.byType(Chip));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Last 6h').last);
    await tester.pumpAndSettle();
    expect(find.text('Last 6h'), findsOneWidget);
    expect(
      containerOf(tester, TimeRangePicker).read(timeRangeProvider),
      const Duration(hours: 6),
    );
  });

  testWidgets('scope selector shows labelled fields', (tester) async {
    await tester.pumpWidget(host(const ScopeSelector()));
    expect(find.text('Application'), findsOneWidget);
    expect(find.text('Environment'), findsOneWidget);
  });

  testWidgets('refresh controls show when data was last refreshed', (
    tester,
  ) async {
    await tester.pumpWidget(host(const RefreshControls()));
    expect(find.textContaining('Updated '), findsOneWidget);
    final before = containerOf(
      tester,
      RefreshControls,
    ).read(refreshedAtProvider);
    await tester.pump(const Duration(milliseconds: 5));
    await tester.tap(find.byTooltip('Refresh now'));
    await tester.pump();
    expect(
      containerOf(
        tester,
        RefreshControls,
      ).read(refreshedAtProvider).isAfter(before),
      isTrue,
    );
  });

  group('panel menu', () {
    testWidgets('offers full screen and copy, but not Explore without a host', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(const PanelFrame(panel: _panel, child: SizedBox())),
      );
      await tester.tap(find.byTooltip('Panel options'));
      await tester.pumpAndSettle();
      expect(find.text('View full screen'), findsOneWidget);
      expect(find.text('Copy query'), findsOneWidget);
      expect(find.text('Explore'), findsNothing);
    });

    testWidgets('Explore hands the query to the host explorer', (tester) async {
      await tester.pumpWidget(
        host(
          const PanelFrame(panel: _panel, child: SizedBox()),
          overrides: [panelExploreEnabledProvider.overrideWithValue(true)],
        ),
      );
      await tester.tap(find.byTooltip('Panel options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Explore'));
      await tester.pumpAndSettle();
      final request = containerOf(
        tester,
        PanelFrame,
      ).read(exploreRequestProvider);
      expect(request?.spec.expression, 'up');
      expect(request?.spec.kind, SignalKind.metrics);
    });

    testWidgets('Explore is hidden when the user may not explore', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          const PanelFrame(panel: _panel, child: SizedBox()),
          overrides: [
            panelExploreEnabledProvider.overrideWithValue(true),
            accessCheckerProvider.overrideWithValue(const DenyAllAccess()),
          ],
        ),
      );
      await tester.tap(find.byTooltip('Panel options'));
      await tester.pumpAndSettle();
      expect(find.text('Explore'), findsNothing);
    });

    testWidgets(
      'menu steps aside while a panel decorator (edit mode) is active',
      (tester) async {
        await tester.pumpWidget(
          host(
            const PanelFrame(panel: _panel, child: SizedBox()),
            overrides: [
              panelDecoratorProvider.overrideWithValue(
                (context, dashboard, panel, child) => child,
              ),
            ],
          ),
        );
        expect(find.byTooltip('Panel options'), findsNothing);
      },
    );
  });

  group('MetricsExplorerView', () {
    const spec = QuerySpec(
      kind: SignalKind.metrics,
      expression: 'rate(http_requests_total[5m])',
      window: Duration(minutes: 15),
      step: Duration(seconds: 30),
    );

    Widget big(Widget child) => host(child, size: const Size(900, 700));

    Finder inTable(String text) => find.descendant(
      of: find.byType(SeriesStatsTable),
      matching: find.text(text),
    );

    testWidgets('shows a table row per series and the series count', (
      tester,
    ) async {
      await tester.pumpWidget(big(const MetricsExplorerView(spec: spec)));
      await tester.pumpAndSettle();
      for (final name in ['instance-a', 'instance-b', 'instance-c']) {
        expect(inTable(name), findsOneWidget);
      }
      expect(find.textContaining('3 series'), findsOneWidget);
    });

    testWidgets('tapping a row hides that series until Show all', (
      tester,
    ) async {
      await tester.pumpWidget(big(const MetricsExplorerView(spec: spec)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Show all'), findsNothing);

      await tester.tap(inTable('instance-b'));
      await tester.pumpAndSettle();
      expect(find.text('Show all (1 hidden)'), findsOneWidget);

      await tester.tap(find.text('Show all (1 hidden)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Show all'), findsNothing);
    });

    testWidgets('hidden series are forgotten when the query changes', (
      tester,
    ) async {
      await tester.pumpWidget(big(const MetricsExplorerView(spec: spec)));
      await tester.pumpAndSettle();
      await tester.tap(inTable('instance-a'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Show all'), findsOneWidget);

      await tester.pumpWidget(
        big(
          MetricsExplorerView(
            spec: spec.copyWith(expression: 'rate(other_total[5m])'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Show all'), findsNothing);
    });

    testWidgets('Copy CSV puts the raw data of every series on the clipboard', (
      tester,
    ) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      await tester.pumpWidget(big(const MetricsExplorerView(spec: spec)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy CSV'));
      await tester.pumpAndSettle();

      expect(
        copied?.split('\n').first,
        'timestamp,instance-a,instance-b,instance-c',
      );
      expect(find.text('Copied 3 series as CSV'), findsOneWidget);
    });
  });

  group('LogListView filter', () {
    const spec = QuerySpec(
      kind: SignalKind.logs,
      expression: '{app="x"}',
      window: Duration(minutes: 30),
      limit: 80,
    );

    Widget logs(String filter) => host(
      LogListView(spec: spec, filter: filter),
      size: const Size(900, 600),
    );

    testWidgets('without a filter every service appears', (tester) async {
      await tester.pumpWidget(logs(''));
      await tester.pumpAndSettle();
      expect(find.textContaining('[worker]'), findsWidgets);
      expect(find.textContaining('[api-gateway]'), findsWidgets);
    });

    testWidgets('filters case-insensitively on the line', (tester) async {
      await tester.pumpWidget(logs('WORKER'));
      await tester.pumpAndSettle();
      expect(find.textContaining('[worker]'), findsWidgets);
      expect(find.textContaining('[api-gateway]'), findsNothing);
    });

    testWidgets('a filter with no matches shows the empty state', (
      tester,
    ) async {
      await tester.pumpWidget(logs('zzz-no-such-text'));
      await tester.pumpAndSettle();
      expect(find.text('No data'), findsOneWidget);
    });
  });
}
