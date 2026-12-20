import 'package:tarsius_core/tarsius_core.dart';

import 'event_aggregator.dart';
import 'event_query.dart';

/// Exposes the operational event store as a metrics source, so KPI panels reuse
/// the existing stat / gauge / time-series widgets unchanged.
class OperationalEventsProvider implements TelemetryProvider, MetricsProvider {
  OperationalEventsProvider(this.config, this.store);

  @override
  final ProviderConfig config;
  final EventStore store;

  @override
  Set<ProviderCapability> get capabilities => {ProviderCapability.metrics};

  @override
  Future<ConnectionStatus> checkConnection() async =>
      ConnectionStatus(state: HealthState.up, checkedAt: DateTime.now());

  @override
  void close() {}

  @override
  Future<MetricsResult> queryMetrics(MetricsQuery query) async {
    final q = EventQuery.parse(query.expression);
    final events = await store.query(
      EventFilter(
        typePattern: q.typePattern,
        applicationId: q.application,
        environmentId: q.environment,
        from: eventQueryStart(query.range, query.step),
        to: query.range.to,
      ),
    );
    return aggregateEvents(q, events, range: query.range, step: query.step);
  }
}
