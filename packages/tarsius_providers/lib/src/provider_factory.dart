import 'package:tarsius_core/tarsius_core.dart';
import 'package:http/http.dart' as http;

import 'in_memory_event_store.dart';
import 'loki_provider.dart';
import 'operational_events_provider.dart';
import 'prometheus_provider.dart';
import 'simulated_provider.dart';
import 'tempo_provider.dart';

TelemetryProvider createProvider(
  ProviderConfig config, {
  http.Client? client,
  EventStore? eventStore,
}) => switch (config.type) {
  ProviderType.prometheus => PrometheusProvider(config, client: client),
  ProviderType.loki => LokiProvider(config, client: client),
  ProviderType.tempo => TempoProvider(config, client: client),
  ProviderType.events => OperationalEventsProvider(
    config,
    eventStore ?? InMemoryEventStore(),
  ),
  ProviderType.simulated => SimulatedProvider(config),
};
