import 'package:tarsius_core/tarsius_core.dart';

import 'http_provider.dart';
import 'time_util.dart';
import 'provider_execution_context.dart';
import 'traceql_validator.dart';

class TempoProvider extends HttpTelemetryProvider
    implements TracesProvider, QueryValidationProvider {
  TempoProvider(
    super.config, {
    super.client,
    TraceQLValidator? traceQLValidator,
  }) : _traceQLValidator = traceQLValidator;

  final TraceQLValidator? _traceQLValidator;

  /// Validates TraceQL only through an injected local parser.
  ///
  /// Tempo's documented HTTP API does not currently expose a dedicated
  /// syntax-only endpoint. This method never falls back to /api/search.
  @override
  Future<QueryValidationResult> validateQuery(
    QueryValidationRequest request,
  ) async {
    if (request.kind != SignalKind.traces) {
      return QueryValidationResult.unsupported(
        'Tempo validates trace expressions only.',
      );
    }

    final validator = _traceQLValidator;
    if (validator == null) {
      return QueryValidationResult.unsupported(
        'No local TraceQL parser is configured for this Tempo provider.',
      );
    }

    try {
      return await validator(request.expression);
    } catch (_) {
      return QueryValidationResult.unavailable(
        'The local TraceQL parser could not complete validation.',
      );
    }
  }

  @override
  Set<ProviderCapability> get capabilities => {ProviderCapability.traces};

  @override
  Future<void> probe() => getText('/ready');

  @override
  Future<TracesResult> queryTraces(TracesQuery query) => _queryTraces(query, null);

  Future<TracesResult> queryTracesWithContext(
    TracesQuery query,
    ProviderExecutionContext context,
  ) => _queryTraces(query, context);

  Future<TracesResult> _queryTraces(
    TracesQuery query,
    ProviderExecutionContext? context,
  ) async {
    final sw = Stopwatch()..start();
    final parameters = {
      if (query.service.isNotEmpty) 'tags': 'service.name=${query.service}',
      'start': '${query.range.from.millisecondsSinceEpoch ~/ 1000}',
      'end': '${query.range.to.millisecondsSinceEpoch ~/ 1000}',
      'limit': '${query.limit}',
    };
    final json = context == null
        ? await getJson('/api/search', parameters)
        : await getJsonWithContext('/api/search', context, parameters);
    final raw = (json['traces'] as List?) ?? const [];
    final traces = raw.map((t) {
      final m = t as Map;
      return TraceSummary(
        traceId: '${m['traceID']}',
        rootService: '${m['rootServiceName'] ?? 'unknown'}',
        rootName: '${m['rootTraceName'] ?? '-'}',
        start: nanosToDateTime('${m['startTimeUnixNano'] ?? '0'}'),
        duration: Duration(
          microseconds: (((m['durationMs'] as num?) ?? 0) * 1000).round(),
        ),
      );
    }).toList();
    return TracesResult(traces: traces, elapsed: sw.elapsed);
  }
}
