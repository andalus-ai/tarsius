import 'package:tarsius_core/tarsius_core.dart';

import 'http_provider.dart';
import 'time_util.dart';
import 'provider_execution_context.dart';

class TempoProvider extends HttpTelemetryProvider implements TracesProvider {
  TempoProvider(super.config, {super.client});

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
