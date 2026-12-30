import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_providers/tarsius_providers.dart';

void main() {
  group('dashboard preset provider validation integration', () {
    test('validates a mixed metrics, logs and traces preset end to end',
        () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        expect(request.method, 'POST');
        expect(request.headers['authorization'], startsWith('Bearer '));
        expect(request.headers.containsKey('x-scope-orgid'), isFalse);

        switch (request.url.path) {
          case '/api/v1/format_query':
            expect(request.bodyFields['query'], contains('demo-app'));
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': request.bodyFields['query'],
              }),
              200,
            );
          case '/loki/api/v1/format_query':
            expect(request.bodyFields['query'], contains('demo-app'));
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': request.bodyFields['query'],
              }),
              200,
            );
          default:
            fail('Unexpected validation request: ${request.url.path}');
        }
      });

      const prometheusConfig = ProviderConfig(
        id: 'prom',
        name: 'Prometheus',
        type: ProviderType.prometheus,
        baseUrl: 'http://prometheus.test',
        bearerToken: 'prom-token',
      );
      const lokiConfig = ProviderConfig(
        id: 'loki',
        name: 'Loki',
        type: ProviderType.loki,
        baseUrl: 'http://loki.test',
        bearerToken: 'loki-token',
      );
      const tempoConfig = ProviderConfig(
        id: 'tempo',
        name: 'Tempo',
        type: ProviderType.tempo,
        baseUrl: 'http://tempo.test',
        bearerToken: 'tempo-token',
      );

      final providers = [
        PrometheusProvider(prometheusConfig, client: client),
        LokiProvider(lokiConfig, client: client),
        TempoProvider(
          tempoConfig,
          client: client,
          traceQLValidator: (expression) {
            expect(expression, isEmpty);
            return QueryValidationResult.valid();
          },
        ),
      ];
      final preset = DashboardPresetCatalog.byId('incident-investigation')!;

      final result = await DashboardPresetValidator.validateQueries(
        preset,
        providers: const [prometheusConfig, lokiConfig, tempoConfig],
        registry: ProviderRegistry(providers),
        resolveExpression: (expression) => expression
            .replaceAll('{{application}}', 'demo-app')
            .replaceAll('{{environment}}', 'test'),
      );

      expect(result.isCompatible, isTrue);
      expect(result.issues, isEmpty);
      expect(requests.map((request) => request.url.path), containsAll([
        '/api/v1/format_query',
        '/loki/api/v1/format_query',
      ]));
      expect(requests, hasLength(2));
      client.close();
    });

    test('backend outage remains a warning and never blocks as invalid',
        () async {
      final client = MockClient((_) async => http.Response(
            'private backend response',
            503,
          ));
      const config = ProviderConfig(
        id: 'prom',
        name: 'Prometheus',
        type: ProviderType.prometheus,
        baseUrl: 'http://prometheus.test',
        bearerToken: 'private-token',
      );
      final provider = PrometheusProvider(config, client: client);
      final preset = DashboardPresetCatalog.byId('service-health')!;

      final result = await DashboardPresetValidator.validateQueries(
        preset,
        providers: const [config],
        registry: ProviderRegistry([provider]),
      );

      expect(result.isCompatible, isTrue);
      expect(result.warningCount, preset.dashboard.panels.length);
      expect(
        result.issues.every(
          (issue) => issue.code == 'query-validation-unavailable',
        ),
        isTrue,
      );
      expect(
        result.issues.map((issue) => issue.message).join(' '),
        isNot(contains('private')),
      );
      client.close();
    });

    test('provider without validation SPI is unsupported, not invalid',
        () async {
      final provider = SimulatedProvider(
        const ProviderConfig(
          id: 'sim',
          name: 'Simulated',
          type: ProviderType.simulated,
          baseUrl: '',
        ),
      );
      final preset = DashboardPresetCatalog.byId('service-health')!;

      final result = await DashboardPresetValidator.validateQueries(
        preset,
        providers: [provider.config],
        registry: ProviderRegistry([provider]),
      );

      expect(result.isCompatible, isTrue);
      expect(result.warningCount, preset.dashboard.panels.length);
      expect(
        result.issues.every(
          (issue) => issue.code == 'query-validation-unsupported',
        ),
        isTrue,
      );
    });
  });
}
