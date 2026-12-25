import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_editor/tarsius_editor.dart';

const _alpha = DashboardDefinition(id: 'd1', name: 'Alpha', panels: []);
const _beta = DashboardDefinition(id: 'd2', name: 'Beta', panels: []);

const _spec = QuerySpec(
  kind: SignalKind.metrics,
  expression: 'rate(http_requests_total[5m])',
  window: Duration(minutes: 30),
);

class _Picked {
  bool done = false;
  DashboardDestination? value;
}

Future<_Picked> openPicker(
  WidgetTester tester,
  List<DashboardDefinition> dashboards,
) async {
  final picked = _Picked();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              picked.value = await showDashboardDestinationPicker(
                context,
                dashboards,
              );
              picked.done = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return picked;
}

void main() {
  group('dashboard destination picker', () {
    testWidgets('preselects the first dashboard', (tester) async {
      final picked = await openPicker(tester, [_alpha, _beta]);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(picked.value?.existingId, 'd1');
      expect(picked.value?.newName, isNull);
    });

    testWidgets('can pick another dashboard', (tester) async {
      final picked = await openPicker(tester, [_alpha, _beta]);
      await tester.tap(find.text('Beta'));
      await tester.pump();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(picked.value?.existingId, 'd2');
    });

    testWidgets('a new dashboard needs a name', (tester) async {
      final picked = await openPicker(tester, [_alpha]);
      await tester.tap(find.text('New dashboard'));
      await tester.pump();
      await tester.tap(find.text('Continue'));
      await tester.pump();
      expect(find.text('Name is required'), findsOneWidget);
      expect(picked.done, isFalse);

      await tester.enterText(find.byType(TextField), '  Fresh  ');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(picked.value?.existingId, isNull);
      expect(picked.value?.newName, 'Fresh');
    });

    testWidgets('with no dashboards, new is preselected', (tester) async {
      await openPicker(tester, const []);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('cancel returns nothing', (tester) async {
      final picked = await openPicker(tester, [_alpha]);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(picked.done, isTrue);
      expect(picked.value, isNull);
    });
  });

  group('addQueryToDashboardFlow', () {
    late AddedPanel? added;
    late bool finished;

    Future<ProviderContainer> start(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      added = null;
      finished = false;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            refreshIntervalProvider.overrideWith(
              () => RefreshIntervalNotifier(Duration.zero),
            ),
            userDashboardsProvider.overrideWith(
              () => UserDashboardsNotifier([_alpha]),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => ElevatedButton(
                  onPressed: () async {
                    added = await addQueryToDashboardFlow(
                      context,
                      ref,
                      type: PanelType.timeSeries,
                      spec: _spec,
                      suggestedTitle: 'My query',
                    );
                    finished = true;
                  },
                  child: const Text('go'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      return ProviderScope.containerOf(tester.element(find.text('go')));
    }

    testWidgets('adds the query as a panel on the chosen dashboard', (
      tester,
    ) async {
      final container = await start(tester);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('New time series panel'), findsOneWidget);
      expect(find.text('My query'), findsWidgets);

      await tester.tap(find.text('Add panel'));
      await tester.pumpAndSettle();

      expect(added?.dashboardId, 'd1');
      expect(added?.dashboardName, 'Alpha');
      final panel = container.read(userDashboardsProvider).single.panels.single;
      expect(panel.title, 'My query');
      expect(panel.type, PanelType.timeSeries);
      expect(panel.query?.expression, _spec.expression);
      expect(panel.query?.window, _spec.window);
      expect(panel.unit, '');
      expect(container.read(selectedDashboardIdProvider), 'd1');
    });

    testWidgets('creates and opens a new dashboard when asked', (tester) async {
      final container = await start(tester);
      await tester.tap(find.text('New dashboard'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Fresh');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add panel'));
      await tester.pumpAndSettle();

      expect(added?.dashboardName, 'Fresh');
      final fresh = container
          .read(userDashboardsProvider)
          .firstWhere((d) => d.name == 'Fresh');
      expect(fresh.panels.length, 1);
      expect(container.read(selectedDashboardIdProvider), fresh.id);
      expect(container.read(dashboardEditorProvider).editing, isTrue);
    });

    testWidgets('cancelling in the editor creates and changes nothing', (
      tester,
    ) async {
      final container = await start(tester);
      await tester.tap(find.text('New dashboard'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Ghost');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(finished, isTrue);
      expect(added, isNull);
      final dashboards = container.read(userDashboardsProvider);
      expect(dashboards.map((d) => d.name), ['Alpha']);
      expect(dashboards.single.panels, isEmpty);
    });
  });
}
