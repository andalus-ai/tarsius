import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';

import 'gateway.dart';

/// Gateway bridge for the concrete Prometheus HTTP adapter. Use this wrapper
/// in ScopedProviderResolver to enable request-scoped HTTP aborts.
class GatewayPrometheusProviderAdapter implements CancellableMetricsProvider {
  GatewayPrometheusProviderAdapter(this.provider);

  final PrometheusProvider provider;

  @override
  Future<MetricsResult> queryMetrics(MetricsQuery query) =>
      provider.queryMetrics(query);

  @override
  Future<MetricsResult> queryMetricsWithContext(
    MetricsQuery query,
    GatewayExecutionContext context,
  ) async {
    try {
      return await provider.queryMetricsWithContext(
        query,
        ProviderExecutionContext(
          deadline: context.deadline,
          cancellation: context.cancellation,
          isCancelled: () => context.isCancelled,
        ),
      );
    } on ProviderRequestCancelledException {
      context.throwIfCancelled();
      rethrow;
    }
  }
}

/// Gateway bridge for the concrete Loki HTTP adapter.
class GatewayLokiProviderAdapter implements CancellableLogsProvider {
  GatewayLokiProviderAdapter(this.provider);

  final LokiProvider provider;

  @override
  Future<LogsResult> queryLogs(LogsQuery query) => provider.queryLogs(query);

  @override
  Future<LogsResult> queryLogsWithContext(
    LogsQuery query,
    GatewayExecutionContext context,
  ) async {
    try {
      return await provider.queryLogsWithContext(
        query,
        ProviderExecutionContext(
          deadline: context.deadline,
          cancellation: context.cancellation,
          isCancelled: () => context.isCancelled,
        ),
      );
    } on ProviderRequestCancelledException {
      context.throwIfCancelled();
      rethrow;
    }
  }
}

/// Gateway bridge for the concrete Tempo HTTP adapter.
class GatewayTempoProviderAdapter implements CancellableTracesProvider {
  GatewayTempoProviderAdapter(this.provider);

  final TempoProvider provider;

  @override
  Future<TracesResult> queryTraces(TracesQuery query) =>
      provider.queryTraces(query);

  @override
  Future<TracesResult> queryTracesWithContext(
    TracesQuery query,
    GatewayExecutionContext context,
  ) async {
    try {
      return await provider.queryTracesWithContext(
        query,
        ProviderExecutionContext(
          deadline: context.deadline,
          cancellation: context.cancellation,
          isCancelled: () => context.isCancelled,
        ),
      );
    } on ProviderRequestCancelledException {
      context.throwIfCancelled();
      rethrow;
    }
  }
}
