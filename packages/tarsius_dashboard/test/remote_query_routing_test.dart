import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';

class _FakeMonitoringQueryClient implements MonitoringQueryClient {
  TarsiusScope? metricsScope;
  MetricsQuery? metricsQuery;
  String? metricsProviderId;
  int metricsCalls = 0;

  @override
  Future<MetricsResult> queryMetrics({
    required TarsiusScope scope,
    required MetricsQuery query,
    String? providerId,
  }) async {
    metricsCalls++;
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
  }) async => const LogsResult(entries: []);

  @override
  Future<TracesResult> queryTraces({
    required TarsiusScope scope,
    required TracesQuery query,
    String? providerId,
  }) async => const TracesResult(traces: []);
}

void main() {
  group('remote monitoring query routing', () {
    const scope = TarsiusScope(
      organizationId: 'org-a',
      applicationId: 'checkout',
      environmentId: 'production',
    );

    test(
      'routes metrics to host client with scope and explicit provider',
      () async {
        final client = _FakeMonitoringQueryClient();
        final container = ProviderContainer(
          overrides: [
            scopeProvider.overrideWith(() => ScopeNotifier(scope)),
            monitoringQueryClientProvider.overrideWithValue(client),
          ],
        );
        addTearDown(container.dispose);

        final result = await container.read(
          metricsResultProvider(
            const QuerySpec(
              kind: SignalKind.metrics,
              expression: 'requests_total',
              providerId: 'prom-eu',
            ),
          ).future,
        );

        expect(result.series, isEmpty);
        expect(client.metricsCalls, 1);
        expect(client.metricsScope, scope);
        expect(client.metricsQuery?.expression, 'requests_total');
        expect(client.metricsProviderId, 'prom-eu');
      },
    );

    test(
      'passes null provider when dashboard uses primary-provider alias',
      () async {
        final client = _FakeMonitoringQueryClient();
        final container = ProviderContainer(
          overrides: [
            scopeProvider.overrideWith(() => ScopeNotifier(scope)),
            monitoringQueryClientProvider.overrideWithValue(client),
          ],
        );
        addTearDown(container.dispose);

        await container.read(
          metricsResultProvider(
            const QuerySpec(
              kind: SignalKind.metrics,
              expression: 'requests_total',
            ),
          ).future,
        );

        expect(client.metricsCalls, 1);
        expect(client.metricsProviderId, isNull);
      },
    );

    test('does not silently fall back when remote client fails', () async {
      final client = _FailingMonitoringQueryClient();
      final container = ProviderContainer(
        overrides: [
          scopeProvider.overrideWith(() => ScopeNotifier(scope)),
          monitoringQueryClientProvider.overrideWithValue(client),
        ],
      );
      addTearDown(container.dispose);

      await expectLater(
        container.read(
          metricsResultProvider(
            const QuerySpec(
              kind: SignalKind.metrics,
              expression: 'requests_total',
            ),
          ).future,
        ),
        throwsA(isA<StateError>()),
      );
      expect(client.metricsCalls, 1);
    });
  });
}

class _FailingMonitoringQueryClient extends _FakeMonitoringQueryClient {
  @override
  Future<MetricsResult> queryMetrics({
    required TarsiusScope scope,
    required MetricsQuery query,
    String? providerId,
  }) async {
    metricsCalls++;
    throw StateError('remote query failed');
  }
}
