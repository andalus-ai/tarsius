import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';
import 'package:test/test.dart';

void main() {
  const config = ProviderConfig(
    id: 'tempo',
    name: 'Tempo',
    type: ProviderType.tempo,
    baseUrl: 'http://tempo.test',
    bearerToken: 'private-token',
  );

  const request = QueryValidationRequest(
    kind: SignalKind.traces,
    expression: '{ resource.service.name = "checkout" }',
  );

  test('without a local parser Tempo reports unsupported', () async {
    var requests = 0;
    final client = MockClient((_) async {
      requests++;
      return http.Response('{}', 200);
    });
    final provider = TempoProvider(config, client: client);

    final result = await provider.validateQuery(request);

    expect(result.status, QueryValidationStatus.unsupported);
    expect(result.diagnostics.join(' '), contains('local TraceQL parser'));
    expect(requests, 0);
  });

  test('uses injected local parser without contacting Tempo', () async {
    var requests = 0;
    String? parsedExpression;
    final client = MockClient((_) async {
      requests++;
      return http.Response('{}', 200);
    });
    final provider = TempoProvider(
      config,
      client: client,
      traceQLValidator: (expression) async {
        parsedExpression = expression;
        return QueryValidationResult.valid(
          normalizedExpression: expression.trim(),
        );
      },
    );

    final result = await provider.validateQuery(request);

    expect(result.status, QueryValidationStatus.valid);
    expect(parsedExpression, request.expression);
    expect(requests, 0);
  });

  test('propagates parser syntax rejection', () async {
    final provider = TempoProvider(
      config,
      traceQLValidator: (_) => QueryValidationResult.invalid(
        ['Unexpected token in TraceQL expression.'],
      ),
    );

    final result = await provider.validateQuery(request);

    expect(result.status, QueryValidationStatus.invalid);
    expect(result.diagnostics.single, contains('Unexpected token'));
  });

  test('parser exception becomes unavailable without leaking details',
      () async {
    final provider = TempoProvider(
      config,
      traceQLValidator: (_) => throw StateError('private-token internal data'),
    );

    final result = await provider.validateQuery(request);

    expect(result.status, QueryValidationStatus.unavailable);
    expect(result.diagnostics.join(' '), isNot(contains('private-token')));
    expect(result.diagnostics.join(' '), isNot(contains('internal data')));
  });

  test('rejects non-trace signal kinds without invoking parser', () async {
    var parserCalls = 0;
    final provider = TempoProvider(
      config,
      traceQLValidator: (_) {
        parserCalls++;
        return QueryValidationResult.valid();
      },
    );

    final result = await provider.validateQuery(
      const QueryValidationRequest(
        kind: SignalKind.metrics,
        expression: 'up',
      ),
    );

    expect(result.status, QueryValidationStatus.unsupported);
    expect(parserCalls, 0);
  });

  test('registry dispatches TraceQL validation to Tempo adapter', () async {
    var parserCalls = 0;
    final provider = TempoProvider(
      config,
      traceQLValidator: (_) {
        parserCalls++;
        return QueryValidationResult.valid();
      },
    );
    final registry = ProviderRegistry([provider]);

    final result = await registry.validateQuery('@traces', request);

    expect(result.status, QueryValidationStatus.valid);
    expect(parserCalls, 1);
  });
}
