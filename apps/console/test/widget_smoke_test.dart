import 'package:tarsius_alerts/tarsius_alerts.dart';
import 'package:tarsius_auth/tarsius_auth.dart';
import 'package:tarsius_console/app.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_console/features/demo/demo_feed.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('console boots and shows the dashboards section', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...authOverrides,
          authProviderProvider.overrideWithValue(StaticAuthProvider.admin()),
          demoFeedProvider.overrideWith((ref) {}),
          alertIntervalProvider.overrideWith(
            () => AlertIntervalNotifier(Duration.zero),
          ),
          // No periodic timer, so the test can finish cleanly.
          refreshIntervalProvider.overrideWith(
            () => RefreshIntervalNotifier(Duration.zero),
          ),
        ],
        child: const ConsoleApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Andalus Observability'), findsOneWidget);
    expect(find.text('Service overview'), findsOneWidget);
  });
}
