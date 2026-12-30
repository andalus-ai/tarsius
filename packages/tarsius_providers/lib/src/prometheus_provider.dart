import 'package:tarsius_core/tarsius_core.dart';

import 'errors.dart';
import 'http_provider.dart';
import 'time_util.dart';
import 'provider_execution_context.dart';

class PrometheusProvider extends HttpTelemetryProvider
    implements MetricsProvider, QueryValidationProvider {
  PrometheusProvider(super.config, {super.client});

  @override
  Set<ProviderCapability> get capabilities => {ProviderCapability.metrics};

  /// Uses Prometheus' documented formatting endpoint as a non-executing
  /// PromQL syntax check. Unlike parse_query, format_query is not experimental.
  @override
  Future<QueryValidationResult> validateQuery(
    QueryValidationRequest request,
  ) {
    if (request.kind != SignalKind.metrics) {
      return Future.value(QueryValidationResult.unsupported(
        'Prometheus validates metric expressions only.',
      ));
    }
    return validateWithEndpoint(
      '/api/v1/format_query',
      request.expression,
      responseHasFormattedExpression: true,
    );
  }

  @override
  Future<void> probe() => getText('/-/healthy');

  @override
  Future<MetricsResult> queryMetrics(MetricsQuery query) =>
      _queryMetrics(query, null);

  Future<MetricsResult> queryMetricsWithContext(
    MetricsQuery query,
    ProviderExecutionContext context,
  ) => _queryMetrics(query, context);

  Future<MetricsResult> _queryMetrics(
    MetricsQuery query,
    ProviderExecutionContext? context,
  ) async {
    final sw = Stopwatch()..start();
    final parameters = {
      'query': query.expression,
      'start': toEpochSeconds(query.range.from),
      'end': toEpochSeconds(query.range.to),
      'step': '${query.step.inSeconds < 1 ? 1 : query.step.inSeconds}s',
    };
    final json = context == null
        ? await getJson('/api/v1/query_range', parameters)
        : await getJsonWithContext('/api/v1/query_range', context, parameters);
    if (json['status'] != 'success') {
      throw ProviderException(
        '${config.name}: ${json['errorType'] ?? 'error'} ${json['error'] ?? ''}',
      );
    }
    final result = ((json['data'] as Map?)?['result'] as List?) ?? const [];
    final series = <Series>[];
    for (final raw in result) {
      final labels = <String, String>{
        for (final e in ((raw as Map)['metric'] as Map? ?? const {}).entries)
          '${e.key}': '${e.value}',
      };
      final points = <DataPoint>[];
      for (final v in (raw['values'] as List? ?? const [])) {
        final pair = v as List;
        final value = double.tryParse('${pair[1]}');
        if (value == null || value.isNaN || value.isInfinite) continue;
        points.add(
          DataPoint(
            DateTime.fromMillisecondsSinceEpoch(
              ((pair[0] as num) * 1000).round(),
            ),
            value,
          ),
        );
      }
      series.add(Series(name: _name(labels), labels: labels, points: points));
    }
    return MetricsResult(series: series, elapsed: sw.elapsed);
  }

  static String _name(Map<String, String> labels) {
    final parts = labels.entries
        .where((e) => e.key != '__name__')
        .map((e) => '${e.key}=${e.value}')
        .toList();
    if (parts.isNotEmpty) return parts.join(', ');
    return labels['__name__'] ?? 'value';
  }
}
