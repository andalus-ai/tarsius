import 'dart:async';

import 'package:test/test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_gateway/tarsius_gateway.dart';

const scope = TarsiusScope(
  organizationId: 'org-a',
  applicationId: 'app-a',
  environmentId: 'prod',
);
final now = DateTime.utc(2026, 12, 20, 12);
final queryRange = TimeRange(
  from: now.subtract(const Duration(minutes: 10)),
  to: now,
);

class FakeAuthenticator implements GatewayAuthenticator {
  FakeAuthenticator(this.principal);
  final Principal? principal;
  @override
  Future<Principal?> authenticate(String bearerToken) async =>
      bearerToken == 'valid' ? principal : null;
}

class FakeMetrics implements MetricsProvider {
  int calls = 0;
  @override
  Future<MetricsResult> queryMetrics(MetricsQuery query) async {
    calls++;
    return const MetricsResult(series: []);
  }
}

class FakeResolver implements ScopedProviderResolver {
  final metricsProvider = FakeMetrics();
  int resolutions = 0;
  @override
  Future<MetricsProvider> metrics(
    TarsiusScope scope,
    String? providerId,
  ) async {
    resolutions++;
    return metricsProvider;
  }

  @override
  Future<LogsProvider> logs(TarsiusScope scope, String? providerId) =>
      throw UnimplementedError();
  @override
  Future<TracesProvider> traces(TarsiusScope scope, String? providerId) =>
      throw UnimplementedError();
}

class _EventResolver implements ScopedProviderResolver {
  _EventResolver(this.events);
  final List<String> events;
  @override
  Future<MetricsProvider> metrics(TarsiusScope scope, String? providerId) async {
    events.add('provider-resolved');
    return _EventMetrics(events);
  }
  @override
  Future<LogsProvider> logs(TarsiusScope scope, String? providerId) =>
      throw UnimplementedError();
  @override
  Future<TracesProvider> traces(TarsiusScope scope, String? providerId) =>
      throw UnimplementedError();
}

class _EventMetrics implements MetricsProvider {
  _EventMetrics(this.events);
  final List<String> events;
  @override
  Future<MetricsResult> queryMetrics(MetricsQuery query) async {
    events.add('provider-query');
    return const MetricsResult(series: []);
  }
}

class _CancellableResolver implements ScopedProviderResolver {
  _CancellableResolver(this.provider);
  final _CancellableMetrics provider;
  @override
  Future<MetricsProvider> metrics(
    TarsiusScope scope,
    String? providerId,
  ) async => provider;
  @override
  Future<LogsProvider> logs(TarsiusScope scope, String? providerId) =>
      throw UnimplementedError();
  @override
  Future<TracesProvider> traces(TarsiusScope scope, String? providerId) =>
      throw UnimplementedError();
}

class _CancellableMetrics implements CancellableMetricsProvider {
  final started = Completer<void>();
  final cancelled = Completer<void>();
  @override
  Future<MetricsResult> queryMetrics(MetricsQuery query) async =>
      const MetricsResult(series: []);
  @override
  Future<MetricsResult> queryMetricsWithContext(
    MetricsQuery query,
    GatewayExecutionContext context,
  ) async {
    started.complete();
    await context.whenCancelled;
    cancelled.complete();
    throw const GatewayException('query_cancelled', 499);
  }
}

class _RecordingObserver implements GatewayExecutionObserver {
  final observations = <GatewayExecutionObservation>[];
  @override
  Future<void> observe(GatewayExecutionObservation observation) async {
    observations.add(observation);
  }
}

class FakeAudit implements GatewayAuditSink {
  final records = <GatewayAuditRecord>[];
  @override
  Future<void> record(GatewayAuditRecord record) async => records.add(record);
}

class CheckpointGuard
    implements GatewayAuthorizationGuard, GatewayExecutionAuthorizationGuard {
  CheckpointGuard(this.events);
  final List<String> events;
  @override
  Future<bool> isAuthorized({
    required Principal principal,
    required Permission permission,
    required TarsiusScope scope,
  }) async {
    events.add('initial-authorization');
    return true;
  }

  @override
  Future<bool> isAuthorizedForExecution({
    required Principal principal,
    required Permission permission,
    required TarsiusScope scope,
    required String? providerId,
  }) async {
    events.add('execution-checkpoint');
    return true;
  }
}

Principal principalFor(TarsiusScope allowedScope) => Principal(
      id: 'user-1',
      displayName: 'Test User',
      assignments: [
        RoleAssignment(
          roleId: 'viewer',
          organizationId: allowedScope.organizationId,
          applicationId: allowedScope.applicationId,
          environmentId: allowedScope.environmentId,
        ),
      ],
    );

void main() {
  late FakeResolver resolver;
  late FakeAudit audit;
  late MonitoringQueryGateway gateway;

  setUp(() {
    resolver = FakeResolver();
    audit = FakeAudit();
    gateway = MonitoringQueryGateway(
      authenticator: FakeAuthenticator(principalFor(scope)),
      providers: resolver,
      audit: audit,
      clock: () => now,
    );
  });

  test('rechecks authorization after provider resolution before dispatch', () async {
    final events = <String>[];
    final guardedGateway = MonitoringQueryGateway(
      authenticator: FakeAuthenticator(principalFor(scope)),
      providers: _EventResolver(events),
      audit: audit,
      authorizationGuard: CheckpointGuard(events),
      clock: () => now,
    );

    await guardedGateway.queryMetrics(
      bearerToken: 'valid',
      scope: scope,
      providerId: 'prom-primary',
      query: MetricsQuery(
        expression: 'up',
        range: queryRange,
        step: const Duration(seconds: 15),
      ),
    );

    expect(events, [
      'initial-authorization',
      'provider-resolved',
      'execution-checkpoint',
      'provider-query',
    ]);
  });

  test(
    'observes redacted cancellation reason and elapsed duration',
    () async {
      final provider = _CancellableMetrics();
      final cancellation = StreamController<void>();
      final observer = _RecordingObserver();
      final observedGateway = MonitoringQueryGateway(
        authenticator: FakeAuthenticator(principalFor(scope)),
        providers: _CancellableResolver(provider),
        audit: audit,
        observer: observer,
        clock: () => DateTime.now().toUtc(),
      );

      final request = observedGateway.queryMetrics(
        bearerToken: 'valid',
        scope: scope,
        cancellation: cancellation.stream,
        cancellationReason: GatewayCancellationReason.clientDisconnected,
        query: MetricsQuery(
          expression: 'sensitive-query-must-not-be-recorded',
          range: TimeRange(
            from: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
            to: DateTime.now().toUtc(),
          ),
          step: const Duration(seconds: 15),
        ),
      );
      await provider.started.future;
      cancellation.add(null);
      await expectLater(request, throwsA(isA<GatewayException>()));
      await provider.cancelled.future;

      final observation = observer.observations.single;
      expect(
        observation.cancellationReason,
        GatewayCancellationReason.clientDisconnected,
      );
      expect(observation.reasonCode, 'query_cancelled');
      expect(observation.duration, greaterThanOrEqualTo(Duration.zero));
      expect(observation.toString(), isNot(contains('sensitive-query')));
      await cancellation.close();
    },
  );

  test('propagates caller cancellation to an opted-in provider', () async {
    final provider = _CancellableMetrics();
    final cancellation = StreamController<void>();
    final guardedGateway = MonitoringQueryGateway(
      authenticator: FakeAuthenticator(principalFor(scope)),
      providers: _CancellableResolver(provider),
      audit: audit,
      clock: () => DateTime.now().toUtc(),
    );

    final request = guardedGateway.queryMetrics(
      bearerToken: 'valid',
      scope: scope,
      cancellation: cancellation.stream,
      query: MetricsQuery(
        expression: 'up',
        range: TimeRange(
          from: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
          to: DateTime.now().toUtc(),
        ),
        step: const Duration(seconds: 15),
      ),
    );
    await provider.started.future;
    cancellation.add(null);

    await expectLater(
      request,
      throwsA(
        isA<GatewayException>().having(
          (e) => e.code,
          'code',
          'query_cancelled',
        ),
      ),
    );
    await provider.cancelled.future;
    await cancellation.close();
  });

  test(
    'signals provider cancellation when the gateway deadline expires',
    () async {
      final provider = _CancellableMetrics();
      final guardedGateway = MonitoringQueryGateway(
        authenticator: FakeAuthenticator(principalFor(scope)),
        providers: _CancellableResolver(provider),
        audit: audit,
        policy: const GatewayPolicy(
          requestTimeout: Duration(milliseconds: 30),
        ),
        clock: () => DateTime.now().toUtc(),
      );

      await expectLater(
        guardedGateway.queryMetrics(
          bearerToken: 'valid',
          scope: scope,
          query: MetricsQuery(
            expression: 'up',
            range: TimeRange(
              from: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
              to: DateTime.now().toUtc(),
            ),
            step: const Duration(seconds: 15),
          ),
        ),
        throwsA(
          isA<GatewayException>().having(
            (e) => e.code,
            'code',
            'upstream_timeout',
          ),
        ),
      );
      await provider.cancelled.future;
    },
  );

  test('rejects missing and invalid bearer tokens', () async {
    await expectLater(
      gateway.queryMetrics(
        bearerToken: '',
        scope: scope,
        query: MetricsQuery(
          expression: 'up',
          range: queryRange,
          step: const Duration(seconds: 15),
        ),
      ),
      throwsA(
        isA<GatewayException>().having((e) => e.statusCode, 'status', 401),
      ),
    );
    await expectLater(
      gateway.queryMetrics(
        bearerToken: 'wrong',
        scope: scope,
        query: MetricsQuery(
          expression: 'up',
          range: queryRange,
          step: const Duration(seconds: 15),
        ),
      ),
      throwsA(
        isA<GatewayException>().having(
          (e) => e.code,
          'code',
          'unauthenticated',
        ),
      ),
    );
    expect(resolver.resolutions, 0);
  });

  test(
    'authorizes scope before resolving provider and audits denial',
    () async {
      const otherScope = TarsiusScope(
        organizationId: 'org-b',
        applicationId: 'app-b',
        environmentId: 'prod',
      );
      await expectLater(
        gateway.queryMetrics(
          bearerToken: 'valid',
          scope: otherScope,
          query: MetricsQuery(
            expression: 'up',
            range: queryRange,
            step: const Duration(seconds: 15),
          ),
        ),
        throwsA(
          isA<GatewayException>().having((e) => e.statusCode, 'status', 403),
        ),
      );
      expect(resolver.resolutions, 0);
      expect(audit.records.single.outcome, 'denied');
      expect(audit.records.single.reasonCode, 'forbidden');
    },
  );

  test(
    'same application and environment IDs in another organization are denied',
    () async {
      const otherOrganization = TarsiusScope(
        organizationId: 'org-b',
        applicationId: 'app-a',
        environmentId: 'prod',
      );
      await expectLater(
        gateway.queryMetrics(
          bearerToken: 'valid',
          scope: otherOrganization,
          query: MetricsQuery(
            expression: 'up',
            range: queryRange,
            step: const Duration(seconds: 15),
          ),
        ),
        throwsA(
          isA<GatewayException>().having((e) => e.statusCode, 'status', 403),
        ),
      );
      expect(resolver.resolutions, 0);
      expect(audit.records.single.reasonCode, 'forbidden');
    },
  );

  test('routes authorized metrics query and audits success', () async {
    final result = await gateway.queryMetrics(
      bearerToken: 'valid',
      scope: scope,
      providerId: 'prom-primary',
      query: MetricsQuery(
        expression: 'up',
        range: queryRange,
        step: const Duration(seconds: 15),
      ),
    );
    expect(result.series, isEmpty);
    expect(resolver.resolutions, 1);
    expect(resolver.metricsProvider.calls, 1);
    expect(audit.records.single.outcome, 'success');
    expect(audit.records.single.providerId, 'prom-primary');
  });

  test('rejects excessive time range before provider resolution', () async {
    await expectLater(
      gateway.queryMetrics(
        bearerToken: 'valid',
        scope: scope,
        query: MetricsQuery(
          expression: 'up',
          range: TimeRange(
            from: now.subtract(const Duration(days: 8)),
            to: now,
          ),
          step: const Duration(seconds: 15),
        ),
      ),
      throwsA(
        isA<GatewayException>().having(
          (e) => e.code,
          'code',
          'query_range_rejected',
        ),
      ),
    );
    expect(resolver.resolutions, 0);
  });

  test('rejects too-fine metrics step and oversized query', () async {
    await expectLater(
      gateway.queryMetrics(
        bearerToken: 'valid',
        scope: scope,
        query: MetricsQuery(
          expression: 'up',
          range: queryRange,
          step: const Duration(seconds: 1),
        ),
      ),
      throwsA(
        isA<GatewayException>().having(
          (e) => e.code,
          'code',
          'query_step_rejected',
        ),
      ),
    );
    expect(resolver.resolutions, 0);
  });

  test('concurrency limiter rejects excess work for a principal', () async {
    final limiter = PrincipalConcurrencyLimiter(maxConcurrent: 1);
    final gate = Completer<void>();
    final first = limiter.run('user-1', () => gate.future);
    await Future<void>.delayed(Duration.zero);
    await expectLater(
      limiter.run('user-1', () async => 'second'),
      throwsA(
        isA<GatewayException>().having(
          (e) => e.code,
          'code',
          'query_concurrency_limit',
        ),
      ),
    );
    gate.complete();
    await first;
  });
}
