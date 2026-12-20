import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarsius_console/features/dashboards/empty_dashboard.dart';
import 'package:tarsius_console/features/explorer/explorer_widgets.dart';
import 'package:tarsius_console/shell/theme_mode_button.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';

Widget host(Widget child, {List<Override> overrides = const []}) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(home: Scaffold(body: child)),
    );

void main() {
  testWidgets('explorer window dropdown accepts a window outside the presets', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        WindowDropdown(value: const Duration(minutes: 30), onChanged: (_) {}),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('30 min'), findsOneWidget);
  });

  testWidgets('empty dashboard prompts editors, not read-only viewers', (
    tester,
  ) async {
    const empty = DashboardDefinition(id: 'd', name: 'D', panels: []);
    await tester.pumpWidget(host(const EmptyDashboard(dashboard: empty)));
    expect(find.text('Add your first panel'), findsOneWidget);

    await tester.pumpWidget(
      host(
        const EmptyDashboard(
          dashboard: DashboardDefinition(
            id: 'e',
            name: 'E',
            panels: [],
            readOnly: true,
          ),
        ),
      ),
    );
    expect(find.text('Add your first panel'), findsNothing);
    expect(find.text('There is nothing to show here yet.'), findsOneWidget);
  });

  testWidgets('empty dashboard hides the prompt without write permission', (
    tester,
  ) async {
    const empty = DashboardDefinition(id: 'd', name: 'D', panels: []);
    await tester.pumpWidget(
      host(
        const EmptyDashboard(dashboard: empty),
        overrides: [
          accessCheckerProvider.overrideWithValue(const DenyAllAccess()),
        ],
      ),
    );
    expect(find.text('Add your first panel'), findsNothing);
  });

  testWidgets('theme button cycles system, light, dark', (tester) async {
    await tester.pumpWidget(host(const ThemeModeButton()));
    final c = ProviderScope.containerOf(
      tester.element(find.byType(ThemeModeButton)),
    );
    expect(c.read(themeModeProvider), ThemeMode.system);
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(c.read(themeModeProvider), ThemeMode.light);
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(c.read(themeModeProvider), ThemeMode.dark);
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(c.read(themeModeProvider), ThemeMode.system);
  });
}
