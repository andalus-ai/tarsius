import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_gateway/tarsius_gateway.dart';
import 'package:tarsius_gateway_shelf/tarsius_gateway_shelf.dart';
import 'package:tarsius_providers/tarsius_providers.dart';

const scope = TarsiusScope(
  organizationId: 'org-a',
  applicationId: 'app-a',
  environmentId: 'prod',
);

class _Authenticator implements GatewayAuthenticator {
  @override
  Future<Principal?> authenticate(String bearerToken) async =>
      bearerToken == 'good'
          ? Principal(
              id: 'operator',
              displayName: 'Operator',
              assignments: const [
                RoleAssignment(
                  roleId: 'viewer',
                  organizationId: 'org-a',
                  applicationId: 'app-a',
                  environmentId: 'prod',
                ),
              ],
            )
          : null;
}

class _Metrics implements MetricsProvider {
  @override
  Future<MetricsResult> queryMetrics(MetricsQuery query) async => MetricsResult(
        elapsed: const Duration(milliseconds: 7),
        series: [
          Series(
            name: 'up',
            labels: const {'job': 'api'},
            points: [DataPoint(DateTime.utc(2026, 12, 20, 12), 1)],
          ),
        ],
      );
}

class _Resolver implements ScopedProviderResolver {
  final _metrics = _Metrics();
  @override
  Future<MetricsProvider> metrics(
    TarsiusScope scope,
    String? providerId,
  ) async =>
      _metrics;
  @override
  Future<LogsProvider> logs(TarsiusScope scope, String? providerId) =>
      throw UnimplementedError();
  @override
  Future<TracesProvider> traces(TarsiusScope scope, String? providerId) =>
      throw UnimplementedError();
}

class _Audit implements GatewayAuditSink {
  @override
  Future<void> record(GatewayAuditRecord record) async {}
}

Request _request({
  String method = 'POST',
  String path = '/api/v1/telemetry/metrics:query',
  String? authorization = 'Bearer good',
  Object? body,
  String contentType = 'application/json',
}) =>
    Request(
      method,
      Uri.parse('http://localhost$path'),
      headers: {
        if (authorization != null) 'authorization': authorization,
        'content-type': contentType,
      },
      body: body ??
          jsonEncode({
            'scope': scope.toJson(),
            'query': {
              'expression': 'up',
              'range': {
                'from': '2026-12-20T11:50:00Z',
                'to': '2026-12-20T12:00:00Z',
              },
              'stepSeconds': 15,
            },
          }),
    );

void main() {
  late TarsiusGatewayHandler handler;

  setUp(() {
    final gateway = MonitoringQueryGateway(
      authenticator: _Authenticator(),
      providers: _Resolver(),
      audit: _Audit(),
      clock: () => DateTime.utc(2026, 12, 20, 12),
    );
    handler = TarsiusGatewayHandler(gateway);
  });

  test(
    'maps the client metrics envelope to normalized response JSON',
    () async {
      final response = await handler.call(_request());
      expect(response.statusCode, 200);
      final body = jsonDecode(await response.readAsString()) as Map;
      expect(body['elapsedMs'], 7);
      expect((body['series'] as List).single['name'], 'up');
      expect((body['series'] as List).single['points'].single['value'], 1);
      expect(response.headers['cache-control'], 'no-store');
    },
  );

  test('rejects missing and malformed bearer credentials', () async {
    final missing = await handler.call(_request(authorization: null));
    expect(missing.statusCode, 401);
    final malformed = await handler.call(_request(authorization: 'Basic abc'));
    expect(malformed.statusCode, 401);
  });

  test('rejects non-POST, unknown route and non-JSON requests', () async {
    expect((await handler.call(_request(method: 'GET'))).statusCode, 405);
    expect((await handler.call(_request(path: '/unknown'))).statusCode, 404);
    expect(
      (await handler.call(_request(contentType: 'text/plain'))).statusCode,
      415,
    );
  });

  test('rejects malformed payload without exposing parser details', () async {
    final response = await handler.call(_request(body: '{not-json'));
    expect(response.statusCode, 400);
    final body = await response.readAsString();
    expect(body, contains('invalid_request'));
    expect(body, isNot(contains('FormatException')));
  });

  test('enforces the request body limit', () async {
    final smallHandler = TarsiusGatewayHandler(
      MonitoringQueryGateway(
        authenticator: _Authenticator(),
        providers: _Resolver(),
        audit: _Audit(),
        clock: () => DateTime.utc(2026, 12, 20, 12),
      ),
      maxRequestBytes: 16,
    );
    final response = await smallHandler.call(_request());
    expect(response.statusCode, 413);
  });

  test('maps authorization failures to a safe response', () async {
    final deniedRequest = _request(
      body: jsonEncode({
        'scope': {
          'organizationId': 'org-other',
          'applicationId': 'app-other',
          'environmentId': 'prod',
        },
        'query': {
          'expression': 'up',
          'range': {
            'from': '2026-12-20T11:50:00Z',
            'to': '2026-12-20T12:00:00Z',
          },
          'stepSeconds': 15,
        },
      }),
    );
    final response = await handler.call(deniedRequest);
    expect(response.statusCode, 403);
    expect(await response.readAsString(), contains('forbidden'));
  });
}
