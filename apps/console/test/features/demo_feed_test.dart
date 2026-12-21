import 'package:flutter_test/flutter_test.dart';
import 'package:tarsius_console/features/demo/demo_feed.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_providers/tarsius_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() {
  test('does not create a live feed when demo mode is disabled', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(demoFeedProvider), isNull);
  });

  test('starts the feed when enabled and stops it on container disposal', () {
    final container = ProviderContainer(
      overrides: [
        demoFeedEnabledProvider.overrideWithValue(true),
        eventStoreProvider.overrideWithValue(InMemoryEventStore()),
      ],
    );

    final feed = container.read(demoFeedProvider);
    expect(feed, isNotNull);
    expect(feed!.isRunning, isTrue);

    container.dispose();
    expect(feed.isRunning, isFalse);
  });

  test('uses the configured seed and feed interval providers', () {
    final store = InMemoryEventStore();
    final config = const DemoSeedConfig(
      history: Duration(minutes: 1),
      scenario: DemoScenario.incident,
      randomSeed: 20261221,
    );
    final container = ProviderContainer(
      overrides: [
        demoFeedEnabledProvider.overrideWithValue(true),
        eventStoreProvider.overrideWithValue(store),
        demoSeedConfigProvider.overrideWithValue(config),
        demoFeedIntervalProvider.overrideWithValue(
          const Duration(seconds: 5),
        ),
      ],
    );
    addTearDown(container.dispose);

    final feed = container.read(demoFeedProvider);
    expect(feed!.config.scenario, DemoScenario.incident);
    expect(feed.interval, const Duration(seconds: 5));
  });
}
