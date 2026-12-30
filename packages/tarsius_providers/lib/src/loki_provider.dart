import 'dart:convert';

import 'package:http/http.dart' as http;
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

  /// Uses Loki's formatting/parser endpoint without running a log query.
  @override
  Future<QueryValidationResult> validateQuery(
    QueryValidationRequest request,
  ) async {
    if (request.kind != SignalKind.logs) {
      return QueryValidationResult.invalid([
        'Loki validates log expressions only.',
      ]);
    }
    if (request.expression.trim().isEmpty) {
      return QueryValidationResult.invalid(['Query expression is empty.']);
    }

    try {
      final response = await getValidationResponse(
        '/loki/api/v1/format_query',
        {'query': request.expression},
      );
      if (response.statusCode == 404 ||
          response.statusCode == 405 ||
          response.statusCode == 501) {
        return QueryValidationResult.unsupported(
          'This Loki server does not expose its query formatter endpoint.',
        );
      }
      if (response.statusCode == 400 || response.statusCode == 422) {
        return QueryValidationResult.invalid([
          'Loki rejected the LogQL expression.',
        ]);
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        return QueryValidationResult.unavailable(
          'Loki query validation is not authorized.',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return QueryValidationResult.unavailable(
          'Loki query validation returned HTTP ${response.statusCode}.',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> ||
          decoded['status'] != 'success' ||
          decoded['data'] is! String) {
        return QueryValidationResult.unavailable(
          'Loki returned an unexpected validation response.',
        );
      }
      return QueryValidationResult.valid(
        normalizedExpression: decoded['data'] as String,
      );
    } on FormatException {
      return QueryValidationResult.unavailable(
        'Loki returned an unreadable validation response.',
      );
    } on http.ClientException {
      return QueryValidationResult.unavailable(
        'Loki query validation is unreachable.',
      );
    } catch (_) {
      return QueryValidationResult.unavailable(
        'Loki query validation is unavailable.',
      );
    }
  }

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
