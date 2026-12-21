import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_http_client/tarsius_http_client.dart';

void main() {
  const scope = TarsiusScope(
    organizationId: 'org-1',
    applicationId: 'app-1',
    environmentId: 'prod',
  );
  final range = TimeRange(
    from: DateTime.utc(2026, 1, 1),
    to: DateTime.utc(2026, 1, 2),
  );

  test(
    'sends bearer token, scope and explicit provider, decodes metrics',
    () async {
      late http.Request captured;
      final client = TarsiusHttpMonitoringQueryClient(
        baseUri: Uri.parse('https://api.example.test/'),
        accessTokenProvider: () async => 'test-token',
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({
              'elapsedMs': 12,
              'series': [
                {
                  'name': 'cpu',
                  'labels': {'host': 'node-1'},
                  'points': [
                    {'time': '2026-01-01T00:00:00Z', 'value': 0.75},
                  ],
                },
              ],
            }),
            200,
          );
        }),
      );

      final result = await client.queryMetrics(
        scope: scope,
        query: MetricsQuery(
          expression: 'cpu_usage',
          range: range,
          step: const Duration(seconds: 15),
        ),
        providerId: 'prometheus-main',
      );

      expect(captured.url.path, '/api/v1/telemetry/metrics:query');
      expect(captured.headers['authorization'], 'Bearer test-token');
      final body = jsonDecode(captured.body) as Map<String, dynamic>;
      expect(body['scope'], scope.toJson());
      expect(body['providerId'], 'prometheus-main');
      expect(body['query']['stepSeconds'], 15);
      expect(result.series.single.latest, 0.75);
      expect(result.elapsed, const Duration(milliseconds: 12));
    },
  );

  test('omits providerId when server should select primary provider', () async {
    late http.Request captured;
    final client = TarsiusHttpMonitoringQueryClient(
      baseUri: Uri.parse('https://api.example.test'),
      accessTokenProvider: () async => 'token',
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response('{"entries":[]}', 200);
      }),
    );
    await client.queryLogs(
      scope: scope,
      query: LogsQuery(expression: '', range: range),
    );
    expect(jsonDecode(captured.body), isNot(contains('providerId')));
  });

  test('maps authorization failures without exposing response body', () async {
    final client = TarsiusHttpMonitoringQueryClient(
      baseUri: Uri.parse('https://api.example.test'),
      accessTokenProvider: () async => 'token',
      httpClient: MockClient(
        (_) async => http.Response('private upstream detail', 403),
      ),
    );
    await expectLater(
      client.queryTraces(
        scope: scope,
        query: TracesQuery(range: range),
      ),
      throwsA(
        isA<MonitoringApiException>()
            .having((e) => e.code, 'code', 'forbidden')
            .having((e) => e.statusCode, 'statusCode', 403),
      ),
    );
  });

  test('rejects oversized response bodies', () async {
    final client = TarsiusHttpMonitoringQueryClient(
      baseUri: Uri.parse('https://api.example.test'),
      accessTokenProvider: () async => 'token',
      maxResponseBytes: 4,
      httpClient: MockClient((_) async => http.Response('{"entries":[]}', 200)),
    );
    await expectLater(
      client.queryLogs(
        scope: scope,
        query: LogsQuery(expression: '', range: range),
      ),
      throwsA(
        isA<MonitoringApiException>().having(
          (e) => e.code,
          'code',
          'response_too_large',
        ),
      ),
    );
  });

  test('requires credentials before making a request', () async {
    var requested = false;
    final client = TarsiusHttpMonitoringQueryClient(
      baseUri: Uri.parse('https://api.example.test'),
      accessTokenProvider: () async => null,
      httpClient: MockClient((_) async {
        requested = true;
        return http.Response('{}', 200);
      }),
    );
    await expectLater(
      client.queryLogs(
        scope: scope,
        query: LogsQuery(expression: '', range: range),
      ),
      throwsA(
        isA<MonitoringApiException>().having(
          (e) => e.code,
          'code',
          'missing_credentials',
        ),
      ),
    );
    expect(requested, isFalse);
  });
}
