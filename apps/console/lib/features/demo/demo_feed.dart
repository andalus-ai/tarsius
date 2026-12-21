import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_providers/tarsius_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Enabled only by the demo deployment profile.
final demoFeedEnabledProvider = Provider<bool>((ref) => false);

/// Shared fixture configuration used for both initial history and live events.
final demoSeedConfigProvider = Provider<DemoSeedConfig>(
  (ref) => const DemoSeedConfig(),
);

final demoFeedIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 2),
);

/// Owns the live feed lifecycle. The feed is started once and stopped when the
/// provider is disposed or its dependencies change.
final demoFeedProvider = Provider<DemoEventFeed?>((ref) {
  if (!ref.watch(demoFeedEnabledProvider)) return null;

  final feed = DemoEventFeed(
    ref.watch(eventStoreProvider),
    config: ref.watch(demoSeedConfigProvider),
    interval: ref.watch(demoFeedIntervalProvider),
  )..start();

  ref.onDispose(feed.stop);
  return feed;
});
