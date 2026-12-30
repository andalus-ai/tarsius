import 'dart:async';

import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';

/// Resolves an access bearer token to a principal from a trusted identity
/// system. Implementations must validate signature, issuer, audience,
/// expiry/revocation and any required session state before returning.
abstract interface class GatewayAuthenticator {
  Future<Principal?> authenticate(String bearerToken);
}

/// Maps a cryptographically authenticated external identity to Tarsius-owned
/// authorization data. Implementations must use the exact issuer + subject
/// pair and load active role assignments from a trusted server-side source.
/// Never derive Tarsius permissions directly from token claims.
abstract interface class GatewayPrincipalDirectory {
  Future<Principal?> resolve({required String issuer, required String subject});
}

/// Resolves providers only within a server-authorized scope. Implementations
/// must load connection secrets from server-side storage, never from requests.
/// Optional asynchronous authorization guard for deployments whose grants
/// must be checked against a live resource registry. Return false to deny.
/// Implementations must fail closed when their backing store is unavailable.
abstract interface class GatewayAuthorizationGuard {
  Future<bool> isAuthorized({
    required Principal principal,
    required Permission permission,
    required TarsiusScope scope,
  });
}

/// Optional final authorization checkpoint. It is invoked after provider
/// resolution and immediately before the upstream query is dispatched.
/// Implementations must re-read authoritative grant and target-binding state;
/// this is a point-in-time check, not cancellation of an already dispatched call.
abstract interface class GatewayExecutionAuthorizationGuard {
  Future<bool> isAuthorizedForExecution({
    required Principal principal,
    required Permission permission,
    required TarsiusScope scope,
    required String? providerId,
  });
}

/// Why a gateway execution was cancelled.
enum GatewayCancellationReason {
  caller,
  clientDisconnected,
  administrative,
  deadlineExceeded,
}

/// Redacted lifecycle observation. It deliberately excludes principal IDs,
/// scopes, provider IDs, query text, credentials and provider error details.
class GatewayExecutionObservation {
  const GatewayExecutionObservation({
    required this.outcome,
    required this.duration,
    this.reasonCode,
    this.cancellationReason,
  });

  final String outcome;
  final Duration duration;
  final String? reasonCode;
  final GatewayCancellationReason? cancellationReason;
}

/// Optional sink for low-cardinality execution lifecycle telemetry.
abstract interface class GatewayExecutionObserver {
  Future<void> observe(GatewayExecutionObservation observation);
}

/// Per-query execution metadata passed to providers that opt into
/// cooperative cancellation. A provider should stop work when [cancellation]
/// emits or when [deadline] is reached, and release any acquired resources.
class GatewayExecutionContext {
  GatewayExecutionContext._(this.deadline, this._clock);

  final DateTime deadline;
  final DateTime Function() _clock;
  Duration get remaining {
    final value = deadline.difference(_clock().toUtc());
    return value.isNegative ? Duration.zero : value;
  }

  final StreamController<void> _cancellation =
      StreamController<void>.broadcast();
  final Completer<void> _cancelled = Completer<void>();
  bool _isCancelled = false;
  GatewayCancellationReason? _cancellationReason;
  GatewayCancellationReason? get cancellationReason => _cancellationReason;

  Stream<void> get cancellation => _cancellation.stream;
  Future<void> get whenCancelled => _cancelled.future;
  bool get isCancelled => _isCancelled;

  /// Throws a safe gateway exception when cancellation or the deadline applies.
  void throwIfCancelled() {
    if (_isCancelled) {
      throw const GatewayException('query_cancelled', 499);
    }
    if (!_clock().toUtc().isBefore(deadline)) {
      throw const GatewayException('upstream_timeout', 504);
    }
  }

  void _cancel([
    GatewayCancellationReason reason = GatewayCancellationReason.caller,
  ]) {
    if (_isCancelled) return;
    _isCancelled = true;
    _cancellationReason = reason;
    _cancelled.complete();
    _cancellation.add(null);
    _cancellation.close();
  }

  void _finish() {
    if (!_cancellation.isClosed) _cancellation.close();
  }
}

/// Optional provider capability for cooperative metrics-query cancellation.
abstract interface class CancellableMetricsProvider implements MetricsProvider {
  Future<MetricsResult> queryMetricsWithContext(
    MetricsQuery query,
    GatewayExecutionContext context,
  );
}

/// Optional provider capability for cooperative logs-query cancellation.
abstract interface class CancellableLogsProvider implements LogsProvider {
  Future<LogsResult> queryLogsWithContext(
    LogsQuery query,
    GatewayExecutionContext context,
  );
}

/// Optional provider capability for cooperative traces-query cancellation.
abstract interface class CancellableTracesProvider implements TracesProvider {
  Future<TracesResult> queryTracesWithContext(
    TracesQuery query,
    GatewayExecutionContext context,
  );
}

abstract interface class ScopedProviderResolver {
  Future<MetricsProvider> metrics(TarsiusScope scope, String? providerId);
  Future<LogsProvider> logs(TarsiusScope scope, String? providerId);
  Future<TracesProvider> traces(TarsiusScope scope, String? providerId);
}

/// Durable, redacted audit sink. Do not include bearer tokens, query payloads,
/// raw provider errors, or telemetry contents in audit records.
abstract interface class GatewayAuditSink {
  Future<void> record(GatewayAuditRecord record);
}

class GatewayAuditRecord {
  const GatewayAuditRecord({
    required this.actorId,
    required this.permission,
    required this.scope,
    required this.outcome,
    required this.at,
    this.providerId,
    this.reasonCode,
  });

  final String actorId;
  final Permission permission;
  final TarsiusScope scope;
  final String outcome;
  final DateTime at;
  final String? providerId;
  final String? reasonCode;
}

class GatewayPolicy {
  const GatewayPolicy({
    this.maxRange = const Duration(days: 7),
    this.minMetricsStep = const Duration(seconds: 5),
    this.maxLogsLimit = 1000,
    this.maxTracesLimit = 500,
    this.requestTimeout = const Duration(seconds: 20),
    this.maxConcurrentPerPrincipal = 4,
  });

  final Duration maxRange;
  final Duration minMetricsStep;
  final int maxLogsLimit;
  final int maxTracesLimit;
  final Duration requestTimeout;
  final int maxConcurrentPerPrincipal;
}

/// A process-local concurrency guard. Production deployments with multiple
/// gateway replicas must replace this with a shared distributed limiter.
class PrincipalConcurrencyLimiter {
  PrincipalConcurrencyLimiter({this.maxConcurrent = 4});

  final int maxConcurrent;
  final Map<String, int> _active = {};

  Future<T> run<T>(String principalId, Future<T> Function() action) async {
    final active = _active[principalId] ?? 0;
    if (active >= maxConcurrent) {
      throw const GatewayException('query_concurrency_limit', 429);
    }
    _active[principalId] = active + 1;
    try {
      return await action();
    } finally {
      final remaining = (_active[principalId] ?? 1) - 1;
      if (remaining == 0) {
        _active.remove(principalId);
      } else {
        _active[principalId] = remaining;
      }
    }
  }
}

class GatewayException implements Exception {
  const GatewayException(this.code, this.statusCode);
  final String code;
  final int statusCode;

  @override
  String toString() => 'GatewayException($code, $statusCode)';
}

/// Framework-neutral application service. Bind this to Shelf, Dart Frog,
/// Alhambra server routes, or another HTTP framework at the composition edge.
class MonitoringQueryGateway {
  MonitoringQueryGateway({
    required GatewayAuthenticator authenticator,
    required ScopedProviderResolver providers,
    required GatewayAuditSink audit,
    GatewayAuthorizationGuard? authorizationGuard,
    GatewayPolicy policy = const GatewayPolicy(),
    PrincipalConcurrencyLimiter? limiter,
    DateTime Function()? clock,
    GatewayExecutionObserver? observer,
  })  : _authenticator = authenticator,
        _providers = providers,
        _audit = audit,
        _authorizationGuard = authorizationGuard,
        _policy = policy,
        _limiter = limiter ??
            PrincipalConcurrencyLimiter(
              maxConcurrent: policy.maxConcurrentPerPrincipal,
            ),
        _clock = clock ?? DateTime.now,
        _observer = observer;

  final GatewayAuthenticator _authenticator;
  final ScopedProviderResolver _providers;
  final GatewayAuditSink _audit;
  final GatewayAuthorizationGuard? _authorizationGuard;
  final GatewayPolicy _policy;
  final PrincipalConcurrencyLimiter _limiter;
  final DateTime Function() _clock;
  final GatewayExecutionObserver? _observer;

  Future<Principal> _principal(String bearerToken) async {
    if (bearerToken.trim().isEmpty) {
      throw const GatewayException('unauthenticated', 401);
    }
    final principal = await _authenticator.authenticate(bearerToken);
    if (principal == null) {
      throw const GatewayException('unauthenticated', 401);
    }
    return principal;
  }

  void _validateScope(TarsiusScope scope) {
    if (scope.organizationId.trim().isEmpty ||
        scope.applicationId.trim().isEmpty ||
        scope.environmentId.trim().isEmpty) {
      throw const GatewayException('invalid_scope', 400);
    }
  }

  void _validateRange(TimeRange range) {
    final now = _clock().toUtc();
    final from = range.from.toUtc();
    final to = range.to.toUtc();
    if (from.isAfter(to) ||
        to.isAfter(now.add(const Duration(minutes: 5))) ||
        range.duration <= Duration.zero ||
        range.duration > _policy.maxRange) {
      throw const GatewayException('query_range_rejected', 400);
    }
  }

  void _authorize(
    Principal principal,
    Permission permission,
    TarsiusScope scope,
  ) {
    if (!PolicyAccessChecker(principal).can(permission, scope: scope)) {
      throw GatewayException('forbidden', 403);
    }
  }

  Future<void> _checkExecutionAuthorization({
    required Principal principal,
    required Permission permission,
    required TarsiusScope scope,
    required String? providerId,
    required GatewayExecutionContext context,
  }) async {
    final guard = _authorizationGuard;
    if (guard == null) return;
    try {
      final executionGuard = guard;
      final bool allowed;
      if (executionGuard is GatewayExecutionAuthorizationGuard) {
        final checkpoint = executionGuard as GatewayExecutionAuthorizationGuard;
        allowed = await checkpoint
            .isAuthorizedForExecution(
              principal: principal,
              permission: permission,
              scope: scope,
              providerId: providerId,
            )
            .timeout(context.remaining);
      } else {
        allowed = await guard
            .isAuthorized(
              principal: principal,
              permission: permission,
              scope: scope,
            )
            .timeout(context.remaining);
      }
      if (!allowed) throw const GatewayException('forbidden', 403);
    } on GatewayException {
      rethrow;
    } on TimeoutException {
      throw const GatewayException('authorization_unavailable', 503);
    } on Exception {
      throw const GatewayException('authorization_unavailable', 503);
    }
  }

  Future<T> _execute<T>({
    required Principal principal,
    required Permission permission,
    required TarsiusScope scope,
    required String? providerId,
    required Future<T> Function(GatewayExecutionContext context) action,
    Stream<void>? cancellation,
    GatewayCancellationReason cancellationReason =
        GatewayCancellationReason.caller,
  }) async {
    final started = _clock().toUtc();
    final stopwatch = Stopwatch()..start();
    String outcome = 'denied';
    String? reason;
    final context = GatewayExecutionContext._(
      started.add(_policy.requestTimeout),
      _clock,
    );
    final cancellationSubscription = cancellation?.listen(
      (_) => context._cancel(cancellationReason),
      onError: (_) => context._cancel(cancellationReason),
    );
    try {
      _authorize(principal, permission, scope);
      final guard = _authorizationGuard;
      if (guard != null) {
        final bool allowed;
        try {
          allowed = await Future.any<bool>([
            guard.isAuthorized(
              principal: principal,
              permission: permission,
              scope: scope,
            ),
            context.whenCancelled.then<bool>(
              (_) => throw const GatewayException('query_cancelled', 499),
            ),
          ]).timeout(context.remaining);
        } on GatewayException {
          rethrow;
        } on TimeoutException {
          rethrow;
        } on Exception {
          throw const GatewayException('authorization_unavailable', 503);
        }
        if (!allowed) {
          throw const GatewayException('forbidden', 403);
        }
      }
      context.throwIfCancelled();
      final result = await _limiter.run(
        principal.id,
        () => Future.any<T>([
          action(context),
          context.whenCancelled.then<T>(
            (_) => throw const GatewayException('query_cancelled', 499),
          ),
        ]).timeout(context.remaining),
      );
      outcome = 'success';
      return result;
    } on TimeoutException {
      context._cancel(GatewayCancellationReason.deadlineExceeded);
      reason = 'upstream_timeout';
      throw const GatewayException('upstream_timeout', 504);
    } on GatewayException catch (e) {
      reason = e.code;
      rethrow;
    } on AccessDeniedException {
      reason = 'forbidden';
      throw GatewayException('forbidden', 403);
    } on ProviderException {
      reason = 'provider_unavailable';
      throw const GatewayException('provider_unavailable', 502);
    } on Exception {
      reason = 'upstream_failure';
      throw const GatewayException('upstream_failure', 502);
    } finally {
      await cancellationSubscription?.cancel();
      context._finish();
      stopwatch.stop();
      final observer = _observer;
      if (observer != null) {
        try {
          await observer.observe(
            GatewayExecutionObservation(
              outcome: outcome,
              reasonCode: reason,
              duration: stopwatch.elapsed,
              cancellationReason: context.cancellationReason,
            ),
          );
        } on Object {
          // Telemetry must never change the query result or audit outcome.
        }
      }
      await _audit.record(
        GatewayAuditRecord(
          actorId: principal.id,
          permission: permission,
          scope: scope,
          providerId: providerId,
          outcome: outcome,
          reasonCode: reason,
          at: started,
        ),
      );
    }
  }

  Future<MetricsResult> queryMetrics({
    required String bearerToken,
    required TarsiusScope scope,
    required MetricsQuery query,
    String? providerId,
    Stream<void>? cancellation,
    GatewayCancellationReason cancellationReason = GatewayCancellationReason.caller,
  }) async {
    final principal = await _principal(bearerToken);
    _validateScope(scope);
    _validateRange(query.range);
    if (query.step < _policy.minMetricsStep || query.step <= Duration.zero) {
      // A smaller step means more samples and is intentionally rejected.
      throw const GatewayException('query_step_rejected', 400);
    }
    if (query.expression.trim().isEmpty || query.expression.length > 4096) {
      throw const GatewayException('invalid_query', 400);
    }
    return _execute(
      principal: principal,
      permission: Permission.metricsQuery,
      scope: scope,
      providerId: providerId,
      cancellation: cancellation,
      cancellationReason: cancellationReason,
      action: (context) async {
        final provider = await _providers.metrics(scope, providerId);
        await _checkExecutionAuthorization(
          principal: principal,
          permission: Permission.metricsQuery,
          scope: scope,
          providerId: providerId,
          context: context,
        );
        context.throwIfCancelled();
        return provider is CancellableMetricsProvider
            ? provider.queryMetricsWithContext(query, context)
            : provider.queryMetrics(query);
      },
    );
  }

  Future<LogsResult> queryLogs({
    required String bearerToken,
    required TarsiusScope scope,
    required LogsQuery query,
    String? providerId,
    Stream<void>? cancellation,
    GatewayCancellationReason cancellationReason = GatewayCancellationReason.caller,
  }) async {
    final principal = await _principal(bearerToken);
    _validateScope(scope);
    _validateRange(query.range);
    if (query.limit < 1 ||
        query.limit > _policy.maxLogsLimit ||
        query.expression.length > 4096) {
      throw const GatewayException('query_limit_rejected', 400);
    }
    return _execute(
      principal: principal,
      permission: Permission.logsQuery,
      scope: scope,
      providerId: providerId,
      cancellation: cancellation,
      cancellationReason: cancellationReason,
      action: (context) async {
        final provider = await _providers.logs(scope, providerId);
        await _checkExecutionAuthorization(
          principal: principal,
          permission: Permission.logsQuery,
          scope: scope,
          providerId: providerId,
          context: context,
        );
        context.throwIfCancelled();
        return provider is CancellableLogsProvider
            ? provider.queryLogsWithContext(query, context)
            : provider.queryLogs(query);
      },
    );
  }

  Future<TracesResult> queryTraces({
    required String bearerToken,
    required TarsiusScope scope,
    required TracesQuery query,
    String? providerId,
    Stream<void>? cancellation,
    GatewayCancellationReason cancellationReason = GatewayCancellationReason.caller,
  }) async {
    final principal = await _principal(bearerToken);
    _validateScope(scope);
    _validateRange(query.range);
    if (query.limit < 1 ||
        query.limit > _policy.maxTracesLimit ||
        query.service.length > 512) {
      throw const GatewayException('query_limit_rejected', 400);
    }
    return _execute(
      principal: principal,
      permission: Permission.tracesQuery,
      scope: scope,
      providerId: providerId,
      cancellation: cancellation,
      cancellationReason: cancellationReason,
      action: (context) async {
        final provider = await _providers.traces(scope, providerId);
        await _checkExecutionAuthorization(
          principal: principal,
          permission: Permission.tracesQuery,
          scope: scope,
          providerId: providerId,
          context: context,
        );
        context.throwIfCancelled();
        return provider is CancellableTracesProvider
            ? provider.queryTracesWithContext(query, context)
            : provider.queryTraces(query);
      },
    );
  }
}
