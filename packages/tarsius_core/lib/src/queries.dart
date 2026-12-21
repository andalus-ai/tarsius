import 'time_range.dart';

class MetricsQuery {
  const MetricsQuery({
    required this.expression,
    required this.range,
    required this.step,
  });
  final String expression;
  final TimeRange range;
  final Duration step;
}

class LogsQuery {
  const LogsQuery({
    required this.expression,
    required this.range,
    this.limit = 100,
  });
  final String expression;
  final TimeRange range;
  final int limit;
}

class TracesQuery {
  const TracesQuery({this.service = '', required this.range, this.limit = 20});
  final String service;
  final TimeRange range;
  final int limit;
}

enum SignalKind { metrics, logs, traces, events }

/// Declarative, value-comparable description of a query. Used as a Riverpod
/// family key and stored inside dashboard definitions.
///
/// [providerId] may be null or `@metrics` / `@logs` / `@traces` to resolve to
/// the primary provider for that signal, keeping dashboards provider-agnostic.
class QuerySpec {
  const QuerySpec({
    required this.kind,
    this.expression = '',
    this.providerId,
    this.window = const Duration(hours: 1),
    this.step = const Duration(seconds: 30),
    this.limit = 100,
  });

  final SignalKind kind;
  final String expression;
  final String? providerId;
  final Duration window;
  final Duration step;
  final int limit;

  String get target => providerId ?? '@${kind.name}';

  QuerySpec copyWith({
    String? expression,
    String? providerId,
    Duration? window,
    Duration? step,
    int? limit,
  }) =>
      QuerySpec(
        kind: kind,
        expression: expression ?? this.expression,
        providerId: providerId ?? this.providerId,
        window: window ?? this.window,
        step: step ?? this.step,
        limit: limit ?? this.limit,
      );

  Map<String, dynamic> toJson() => {
        'kind': kind.name,
        'expression': expression,
        if (providerId != null) 'provider': providerId,
        'windowSeconds': window.inSeconds,
        'stepSeconds': step.inSeconds,
        'limit': limit,
      };

  factory QuerySpec.fromJson(Map<String, dynamic> json) => QuerySpec(
        kind: SignalKind.values.byName(json['kind'] as String),
        expression: (json['expression'] as String?) ?? '',
        providerId: json['provider'] as String?,
        window:
            Duration(seconds: (json['windowSeconds'] as num?)?.toInt() ?? 3600),
        step: Duration(seconds: (json['stepSeconds'] as num?)?.toInt() ?? 30),
        limit: (json['limit'] as num?)?.toInt() ?? 100,
      );

  @override
  bool operator ==(Object other) =>
      other is QuerySpec &&
      other.kind == kind &&
      other.expression == expression &&
      other.providerId == providerId &&
      other.window == window &&
      other.step == step &&
      other.limit == limit;

  @override
  int get hashCode =>
      Object.hash(kind, expression, providerId, window, step, limit);
}
