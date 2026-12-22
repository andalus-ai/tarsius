import 'queries.dart';
import 'scope.dart';
import 'signals.dart';

/// Executes telemetry queries for an authorized [TarsiusScope].
///
/// Implementations may be backed by a remote Tarsius API/BFF or a trusted
/// local data plane. This interface deliberately contains no transport,
/// authentication, provider-secret, or UI concerns.
///
/// [scope] identifies the requested resource; it is not proof that the caller
/// is authorized to access it. Remote implementations must authenticate the
/// caller independently and enforce access to the scope and provider on the
/// server. A client must never treat this interface as a substitute for
/// server-side authorization.
abstract interface class MonitoringQueryClient {
  /// Queries metrics for [scope].
  ///
  /// When [providerId] is null, the implementation selects the configured
  /// primary metrics provider for the authorized scope.
  Future<MetricsResult> queryMetrics({
    required TarsiusScope scope,
    required MetricsQuery query,
    String? providerId,
  });

  /// Queries logs for [scope].
  ///
  /// When [providerId] is null, the implementation selects the configured
  /// primary logs provider for the authorized scope.
  Future<LogsResult> queryLogs({
    required TarsiusScope scope,
    required LogsQuery query,
    String? providerId,
  });

  /// Queries traces for [scope].
  ///
  /// When [providerId] is null, the implementation selects the configured
  /// primary traces provider for the authorized scope.
  Future<TracesResult> queryTraces({
    required TarsiusScope scope,
    required TracesQuery query,
    String? providerId,
  });
}
