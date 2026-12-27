import 'dart:async';
import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_gateway/tarsius_gateway.dart';
import 'package:tarsius_gateway_shelf/tarsius_gateway_shelf.dart';
import 'package:tarsius_providers/tarsius_providers.dart';

const _scope = TarsiusScope(
  organizationId: 'org-a',
  applicationId: 'app-a',
  environmentId: 'prod',
);

class _Authenticator implements GatewayAuthenticator {
  @override
  Future<Principal?> authenticate(String bearerToken) async => Principal(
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
      );
}

class _BlockingMetrics implements MetricsProvider {
  final pending = Completer<MetricsResult>();

  @override
  Future<MetricsResult> queryMetrics(MetricsQuery query) => pending.future;
}

class _Resolver implements ScopedProviderResolver {
  _Resolver(this.provider);
  final MetricsProvider provider;

  @override
  Future<MetricsProvider> metrics(TarsiusScope scope, String? providerId) async => provider;
  @override
  Future<LogsProvider> logs(TarsiusScope scope, String? providerId) => throw UnimplementedError();
  @override
  Future<TracesProvider> traces(TarsiusScope scope, String? providerId) => throw UnimplementedError();
}

class _Audit implements GatewayAuditSink {
  @override
  Future<void> record(GatewayAuditRecord record) async {}
}

Request _request({Map<String, Object>? context}) => Request(
      'POST',
      Uri.parse('http://localhost/api/v1/telemetry/metrics:query'),
      headers: const {
        'authorization': 'Bearer good',
        'content-type': 'application/json',
      },
      body: jsonEncode({
        'scope': _scope.toJson(),
        'query': {
          'expression': 'up',
          'range': {
            'from': '2026-12-20T11:50:00Z',
            'to': '2026-12-20T12:00:00Z',
          },
          'stepSeconds': 15,
        },
      }),
      context: context,
    );

void main() {
  test('host disconnect signal cancels a query after body parsing', () async {
    final provider = _BlockingMetrics();
    final gateway = MonitoringQueryGateway(
      authenticator: _Authenticator(),
      providers: _Resolver(provider),
      audit: _Audit(),
      clock: () => DateTime.utc(2026, 12, 20, 12),
    );
    final handler = TarsiusGatewayHandler(gateway);
    final disconnected = Completer<void>();
    final signal = TarsiusGatewayDisconnectSignal(disconnected.future);

    final pendingResponse = handler.call(_request(
      context: {TarsiusGatewayDisconnectSignal.contextKey: signal},
    ));
    // The query is now waiting on the deliberately blocked provider.
    await Future<void>.delayed(const Duration(milliseconds: 10));
    disconnected.complete();

    final response = await pendingResponse;
    expect(response.statusCode, 499);
    expect(await response.readAsString(), contains('query_cancelled'));
  });

  test('disconnect signal is optional when host cannot observe it', () async {
    final signal = TarsiusGatewayDisconnectSignal(Future<void>.value());
    expect(signal.cancellation, emits(isNull));
  });
}
