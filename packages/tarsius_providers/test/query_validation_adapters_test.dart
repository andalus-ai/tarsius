import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';
import 'package:test/test.dart';

void main() {
  ProviderConfig config(ProviderType type, String id) => ProviderConfig(
        id: id, name: id, type: type, baseUrl: 'http://backend.test',
        bearerToken: 'sample-secret',
      );

  test('Prometheus formats PromQL without executing a metrics query', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/format_query');
      expect(request.headers['content-type'],
          contains('application/x-www-form-urlencoded'));
      expect(request.bodyFields['query'], 'sum(rate(requests[5m]))');
      return http.Response(jsonEncode({
        'status': 'success', 'data': 'sum(rate(requests[5m]))'
      }), 200);
    });
    final provider = PrometheusProvider(config(ProviderType.prometheus, 'prom'),
        client: client);
    final result = await provider.validateQuery(
      const QueryValidationRequest(
        kind: SignalKind.metrics, expression: 'sum(rate(requests[5m]))',
      ),
    );
    expect(result.status, QueryValidationStatus.valid);
    expect(result.normalizedExpression, 'sum(rate(requests[5m]))');
  });

  test('Loki formats LogQL as a syntax check', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/loki/api/v1/format_query');
      expect(request.bodyFields['query'], '{app= "api"}');
      return http.Response(jsonEncode({
        'status': 'success', 'data': '{app="api"}'
      }), 200);
    });
    final provider = LokiProvider(config(ProviderType.loki, 'loki'),
        client: client);
    final result = await provider.validateQuery(
      const QueryValidationRequest(
        kind: SignalKind.logs, expression: '{app= "api"}',
      ),
    );
    expect(result.status, QueryValidationStatus.valid);
    expect(result.normalizedExpression, '{app="api"}');
  });

  test('HTTP parser rejection is invalid without forwarding response body',
      () async {
    final client = MockClient((request) async =>
        http.Response('backend details', 400));
    final provider = LokiProvider(config(ProviderType.loki, 'loki'),
        client: client);
    final result = await provider.validateQuery(
      const QueryValidationRequest(kind: SignalKind.logs, expression: '{bad'),
    );
    expect(result.status, QueryValidationStatus.invalid);
    expect(result.diagnostics.join(), isNot(contains('backend details')));
  });

  test('missing parser endpoint is unsupported', () async {
    final client = MockClient((request) async => http.Response('missing', 404));
    final provider = PrometheusProvider(config(ProviderType.prometheus, 'prom'),
        client: client);
    final result = await provider.validateQuery(
      const QueryValidationRequest(kind: SignalKind.metrics, expression: 'up'),
    );
    expect(result.status, QueryValidationStatus.unsupported);
  });

  test('backend outage is unavailable', () async {
    final client = MockClient((request) async => http.Response('failure', 503));
    final provider = LokiProvider(config(ProviderType.loki, 'loki'),
        client: client);
    final result = await provider.validateQuery(
      const QueryValidationRequest(
        kind: SignalKind.logs, expression: '{app="api"}',
      ),
    );
    expect(result.status, QueryValidationStatus.unavailable);
    expect(result.diagnostics.join(), isNot(contains('failure')));
  });

  test('successful but unexpected formatting response is unavailable',
      () async {
    final client = MockClient((request) async => http.Response(
          jsonEncode({'status': 'success', 'data': {'unexpected': true}}),
          200,
        ));
    final provider = PrometheusProvider(config(ProviderType.prometheus, 'prom'),
        client: client);
    final result = await provider.validateQuery(
      const QueryValidationRequest(kind: SignalKind.metrics, expression: 'up'),
    );
    expect(result.status, QueryValidationStatus.unavailable);
  });

  test('signal kind mismatch does not call backend', () async {
    var requests = 0;
    final client = MockClient((request) async {
      requests++;
      return http.Response('{}', 200);
    });
    final provider = LokiProvider(config(ProviderType.loki, 'loki'),
        client: client);
    final result = await provider.validateQuery(
      const QueryValidationRequest(kind: SignalKind.metrics, expression: 'up'),
    );
    expect(result.status, QueryValidationStatus.unsupported);
    expect(requests, 0);
  });
}
