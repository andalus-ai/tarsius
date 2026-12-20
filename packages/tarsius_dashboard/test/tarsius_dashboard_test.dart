import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/src/panels/panel_frame.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';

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

Widget host(Widget child, {List<Override> overrides = const []}) =>
    ProviderScope(
      overrides: [
        // No periodic timers, so widget tests finish cleanly.
        refreshIntervalProvider.overrideWith(
          () => RefreshIntervalNotifier(Duration.zero),
        ),
        ...overrides,
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Center(child: SizedBox(width: 320, height: 220, child: child)),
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
}
