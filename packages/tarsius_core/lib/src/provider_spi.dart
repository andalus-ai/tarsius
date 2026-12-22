import 'queries.dart';
import 'signals.dart';

enum ProviderType {
  prometheus,
  loki,
  tempo,
  events,
  simulated;

  String get label => switch (this) {
        ProviderType.prometheus => 'Prometheus',
        ProviderType.loki => 'Grafana Loki',
        ProviderType.tempo => 'Grafana Tempo',
        ProviderType.events => 'Operational events',
        ProviderType.simulated => 'Simulated',
      };

  /// The events provider is addressed explicitly, never via `@metrics`.
  bool get aliasEligible => this != ProviderType.events;

  Set<ProviderCapability> get capabilities => switch (this) {
        ProviderType.prometheus => {ProviderCapability.metrics},
        ProviderType.loki => {ProviderCapability.logs},
        ProviderType.tempo => {ProviderCapability.traces},
        ProviderType.events => {ProviderCapability.metrics},
        ProviderType.simulated => ProviderCapability.values.toSet(),
      };
}

enum ProviderCapability { metrics, logs, traces }

class ProviderConfig {
  const ProviderConfig({
    required this.id,
    required this.name,
    required this.type,
    required this.baseUrl,
    this.bearerToken,
  });

  final String id;
  final String name;
  final ProviderType type;
  final String baseUrl;
  final String? bearerToken;

  ProviderConfig copyWith(
          {String? name, String? baseUrl, String? bearerToken}) =>
      ProviderConfig(
        id: id,
        name: name ?? this.name,
        type: type,
        baseUrl: baseUrl ?? this.baseUrl,
        bearerToken: bearerToken ?? this.bearerToken,
      );

  /// The bearer token is a secret and is omitted unless explicitly requested.
  Map<String, dynamic> toJson({bool includeToken = false}) => {
        'id': id,
        'name': name,
        'type': type.name,
        'baseUrl': baseUrl,
        if (includeToken && bearerToken != null) 'bearerToken': bearerToken,
      };

  factory ProviderConfig.fromJson(Map<String, dynamic> j) => ProviderConfig(
        id: j['id'] as String,
        name: j['name'] as String,
        type: ProviderType.values.byName(j['type'] as String),
        baseUrl: (j['baseUrl'] as String?) ?? '',
        bearerToken: j['bearerToken'] as String?,
      );
}

enum HealthState { up, down, unknown }

class ConnectionStatus {
  const ConnectionStatus({
    required this.state,
    required this.checkedAt,
    this.latency,
    this.message,
  });
  final HealthState state;
  final DateTime checkedAt;
  final Duration? latency;
  final String? message;
}

/// Base contract: identity, capabilities and health. Signal-specific
/// behaviour is added by implementing [MetricsProvider], [LogsProvider] and/or
/// [TracesProvider], so a metrics-only backend never stubs logs or traces.
abstract interface class TelemetryProvider {
  ProviderConfig get config;
  Set<ProviderCapability> get capabilities;
  Future<ConnectionStatus> checkConnection();
  void close();
}

abstract interface class MetricsProvider {
  Future<MetricsResult> queryMetrics(MetricsQuery query);
}

abstract interface class LogsProvider {
  Future<LogsResult> queryLogs(LogsQuery query);
}

abstract interface class TracesProvider {
  Future<TracesResult> queryTraces(TracesQuery query);
}
