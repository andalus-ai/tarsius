import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_providers/tarsius_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Streams live demo events into the event store while the console is open.
/// Replace with real ingestion (host apps calling `EventStore.append`).
final demoFeedProvider = Provider<void>((ref) {
  final feed = DemoEventFeed(ref.watch(eventStoreProvider))..start();
  ref.onDispose(feed.stop);
});
