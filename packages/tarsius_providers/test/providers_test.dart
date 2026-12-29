import 'dart:convert';

import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  final range = TimeRange.last(const Duration(hours: 1));

  test('Prometheus matrix response is parsed into series', () async {
    final client = MockClient((req) async {
      expect(req.url.path, '/api/v1/query_range');
      return http.Response(
        jsonEncode({
          'status': 'success',
          'data': {
            'resultType': 'matrix',
            'result': [
              {
                'metric': {'instance': 'a'},
                'values': [
                  [1700000000, '1.5'],
                  [1700000015, 'NaN'],
                  [1700000030, '2.5'],
                ],
              },
            ],
          },
        }),
        200,
      );
    });
    final p = PrometheusProvider(
      const ProviderConfig(
        id: 'p',
        name: 'p',
        type: ProviderType.prometheus,
        baseUrl: 'http://x:9090',
      ),
      client: client,
    );
    final r = await p.queryMetrics(
      MetricsQuery(
        expression: 'up',
        range: range,
        step: const Duration(seconds: 15),
      ),
    );
    expect(r.series.single.name, 'instance=a');
    expect(r.series.single.points.length, 2);
  });

  test('Loki streams are flattened and sorted newest first', () async {
    final client = MockClient(
      (req) async => http.Response(
        jsonEncode({
          'status': 'success',
          'data': {
            'result': [
              {
                'stream': {'level': 'error'},
                'values': [
                  ['1700000000000000000', 'boom'],
                  ['1700000005000000000', 'later'],
                ],
              },
            ],
          },
        }),
        200,
      ),
    );
    final p = LokiProvider(
      const ProviderConfig(
        id: 'l',
        name: 'l',
        type: ProviderType.loki,
        baseUrl: 'http://x:3100',
      ),
      client: client,
    );
    final r = await p.queryLogs(LogsQuery(expression: '{a="b"}', range: range));
    expect(r.entries.first.line, 'later');
    expect(r.entries.first.level, LogLevel.error);
  });

  test('registry resolves capability aliases', () {
    final reg = ProviderRegistry([
      SimulatedProvider(
        const ProviderConfig(
          id: 'sim',
          name: 's',
          type: ProviderType.simulated,
          baseUrl: '',
        ),
      ),
    ]);
    expect(reg.require<MetricsProvider>('@metrics'), isA<MetricsProvider>());
    expect(
      () => reg.require<MetricsProvider>('missing'),
      throwsA(isA<ProviderException>()),
    );
  });


  test('empty trace service filter remains valid for provider validation', () async {
    final provider = _ValidatingSimulatedProvider();
    final registry = ProviderRegistry([provider]);
    final result = await registry.validateQuery(
      'validating',
      const QueryValidationRequest(
        kind: SignalKind.traces,
        expression: '',
      ),
    );

    expect(result.status, QueryValidationStatus.valid);
    expect(provider.validationCalls, 1);
  });

  test('registry reports unsupported when provider has no validator', () async {
    final provider = SimulatedProvider(
      const ProviderConfig(
        id: 'sim',
        name: 'demo',
        type: ProviderType.simulated,
        baseUrl: '',
      ),
    );
    final registry = ProviderRegistry([provider]);
    final result = await registry.validateQuery(
      '@metrics',
      const QueryValidationRequest(
        kind: SignalKind.metrics,
        expression: 'up',
      ),
    );

    expect(result.status, QueryValidationStatus.unsupported);
  });

  test('registry dispatches validation by explicit id and alias', () async {
    final provider = _ValidatingSimulatedProvider();
    final registry = ProviderRegistry([provider]);
    const request = QueryValidationRequest(
      kind: SignalKind.metrics,
      expression: 'up',
    );

    final byId = await registry.validateQuery('validating', request);
    final byAlias = await registry.validateQuery('@metrics', request);

    expect(byId.status, QueryValidationStatus.valid);
    expect(byAlias.status, QueryValidationStatus.valid);
    expect(provider.validationCalls, 2);
    expect(provider.queryCalls, 0);
  });

  test('empty expression is rejected before provider dispatch', () async {
    final provider = _ValidatingSimulatedProvider();
    final registry = ProviderRegistry([provider]);
    final result = await registry.validateQuery(
      'validating',
      const QueryValidationRequest(
        kind: SignalKind.metrics,
        expression: '  ',
      ),
    );

    expect(result.status, QueryValidationStatus.invalid);
    expect(provider.validationCalls, 0);
  });

  test('validator failures become unavailable without leaking exceptions',
      () async {
    final provider = _ValidatingSimulatedProvider(throws: true);
    final registry = ProviderRegistry([provider]);
    final result = await registry.validateQuery(
      'validating',
      const QueryValidationRequest(
        kind: SignalKind.metrics,
        expression: 'up',
      ),
    );

    expect(result.status, QueryValidationStatus.unavailable);
    expect(result.diagnostics.join(), isNot(contains('secret-token')));
  });
}

class _ValidatingSimulatedProvider extends SimulatedProvider
    implements QueryValidationProvider {
  _ValidatingSimulatedProvider({this.throws = false})
      : super(const ProviderConfig(
          id: 'validating',
          name: 'validating',
          type: ProviderType.simulated,
          baseUrl: '',
          bearerToken: 'secret-token',
        ));

  final bool throws;
  int validationCalls = 0;
  int queryCalls = 0;

  @override
  Future<QueryValidationResult> validateQuery(
    QueryValidationRequest request,
  ) async {
    validationCalls++;
    if (throws) throw StateError('secret-token backend failure');
    return QueryValidationResult.valid(
      normalizedExpression: request.expression.trim(),
    );
  }

  @override
  Future<MetricsResult> queryMetrics(MetricsQuery query) {
    queryCalls++;
    return super.queryMetrics(query);
  }
}
