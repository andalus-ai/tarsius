import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Operational event store. Hosts override this (or pass it via the embed
/// config) and append events from their own code.
final eventStoreProvider = Provider<EventStore>((ref) => InMemoryEventStore());
