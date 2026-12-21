import 'package:test/test.dart';
import 'package:tarsius_core/tarsius_core.dart';

class _RecordingMonitoringClient implements MonitoringQueryClient {
  TarsiusScope? metricsScope;
  MetricsQuery? metricsQuery;
  String? metricsProviderId;

  TarsiusScope? logsScope;
  LogsQuery? logsQuery;
  String? logsProviderId;

  TarsiusScope? tracesScope;
  TracesQuery? tracesQuery;
  String? tracesProviderId;

  @override
  Future<MetricsResult> queryMetrics({
    required TarsiusScope scope,
    required MetricsQuery query,
    String? providerId,
  }) async {
    metricsScope = scope;
    metricsQuery = query;
    metricsProviderId = providerId;
    return const MetricsResult(series: []);
  }

  @override
  Future<LogsResult> queryLogs({
    required TarsiusScope scope,
    required LogsQuery query,
    String? providerId,
  }) async {
    logsScope = scope;
    logsQuery = query;
    logsProviderId = providerId;
    return const LogsResult(entries: []);
  }

  @override
  Future<TracesResult> queryTraces({
    required TarsiusScope scope,
    required TracesQuery query,
    String? providerId,
  }) async {
    tracesScope = scope;
    tracesQuery = query;
    tracesProviderId = providerId;
    return const TracesResult(traces: []);
  }
}

void main() {
  group('MonitoringQueryClient', () {
    const scope = TarsiusScope(
      organizationId: 'org-a',
      applicationId: 'checkout',
      environmentId: 'production',
    );

    test('supports metrics queries with optional provider selection', () async {
      final client = _RecordingMonitoringClient();
      final query = MetricsQuery(
        expression: 'http_requests_total',
        range: TimeRange(
          from: DateTime.utc(2026, 1, 1),
          to: DateTime.utc(2026, 1, 2),
        ),
        step: const Duration(seconds: 15),
      );

      final result = await client.queryMetrics(
        scope: scope,
        query: query,
        providerId: 'prom-primary',
      );

      expect(result.series, isEmpty);
      expect(client.metricsScope, scope);
      expect(client.metricsQuery, same(query));
      expect(client.metricsProviderId, 'prom-primary');
    });

    test('supports logs queries without choosing a client-side provider',
        () async {
      final client = _RecordingMonitoringClient();
      final query = LogsQuery(
        expression: '{service="checkout"}',
        range: TimeRange(
          from: DateTime.utc(2026, 1, 1),
          to: DateTime.utc(2026, 1, 2),
        ),
        limit: 250,
      );

      final result = await client.queryLogs(scope: scope, query: query);

      expect(result.entries, isEmpty);
      expect(client.logsScope, scope);
      expect(client.logsQuery, same(query));
      expect(client.logsProviderId, isNull);
    });

    test('supports traces queries and explicit provider selection', () async {
      final client = _RecordingMonitoringClient();
      final query = TracesQuery(
        service: 'checkout-api',
        range: TimeRange(
          from: DateTime.utc(2026, 1, 1),
          to: DateTime.utc(2026, 1, 2),
        ),
        limit: 50,
      );

      final result = await client.queryTraces(
        scope: scope,
        query: query,
        providerId: 'tempo-eu',
      );

      expect(result.traces, isEmpty);
      expect(client.tracesScope, scope);
      expect(client.tracesQuery, same(query));
      expect(client.tracesProviderId, 'tempo-eu');
    });
  });
}
