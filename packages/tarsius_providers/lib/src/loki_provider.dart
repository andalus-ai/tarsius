import 'package:tarsius_core/tarsius_core.dart';

import 'errors.dart';
import 'http_provider.dart';
import 'time_util.dart';
import 'provider_execution_context.dart';

class LokiProvider extends HttpTelemetryProvider
    implements LogsProvider, QueryValidationProvider {
  LokiProvider(super.config, {super.client});

  @override
  Set<ProviderCapability> get capabilities => {ProviderCapability.logs};

  /// Loki's formatter parses LogQL and rejects invalid expressions without
  /// evaluating them against stored log data.
  @override
  Future<QueryValidationResult> validateQuery(
    QueryValidationRequest request,
  ) {
    if (request.kind != SignalKind.logs) {
      return Future.value(QueryValidationResult.unsupported(
        'Loki validates log expressions only.',
      ));
    }
    return validateWithEndpoint(
      '/loki/api/v1/format_query',
      request.expression,
      responseHasFormattedExpression: true,
    );
  }

  @override
  Future<void> probe() => getText('/ready');

  @override
  Future<LogsResult> queryLogs(LogsQuery query) => _queryLogs(query, null);

  Future<LogsResult> queryLogsWithContext(
    LogsQuery query,
    ProviderExecutionContext context,
  ) => _queryLogs(query, context);

  Future<LogsResult> _queryLogs(
    LogsQuery query,
    ProviderExecutionContext? context,
  ) async {
    final sw = Stopwatch()..start();
    final parameters = {
      'query': query.expression,
      'start': toNanos(query.range.from),
      'end': toNanos(query.range.to),
      'limit': '${query.limit}',
      'direction': 'backward',
    };
    final json = context == null
        ? await getJson('/loki/api/v1/query_range', parameters)
        : await getJsonWithContext('/loki/api/v1/query_range', context, parameters);
    if (json['status'] != 'success') {
      throw ProviderException(
        '${config.name}: ${json['error'] ?? 'query failed'}',
      );
    }
    final streams = ((json['data'] as Map?)?['result'] as List?) ?? const [];
    final entries = <LogEntry>[];
    for (final s in streams) {
      final labels = <String, String>{
        for (final e in ((s as Map)['stream'] as Map? ?? const {}).entries)
          '${e.key}': '${e.value}',
      };
      for (final v in (s['values'] as List? ?? const [])) {
        final pair = v as List;
        final line = '${pair[1]}';
        entries.add(
          LogEntry(
            time: nanosToDateTime('${pair[0]}'),
            line: line,
            level: LogLevel.resolve(
              labels['level'] ?? labels['detected_level'],
              line,
            ),
            labels: labels,
          ),
        );
      }
    }
    entries.sort((a, b) => b.time.compareTo(a.time));
    return LogsResult(
      entries: entries.take(query.limit).toList(),
      elapsed: sw.elapsed,
    );
  }
}
