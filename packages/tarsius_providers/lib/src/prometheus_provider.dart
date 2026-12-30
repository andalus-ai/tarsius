import 'dart:convert';

import 'package:http/http.dart' as http;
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

  /// Uses Prometheus' experimental parse_query endpoint; no metric query runs.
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
      '/api/v1/parse_query',
      request.expression,
      responseHasFormattedExpression: false,
    );
  }

  @override
  Future<void> probe() => getText('/-/healthy');

  /// Uses Prometheus' non-executing parse endpoint. Older servers that do not
  /// expose it remain explicitly unsupported.
  @override
  Future<QueryValidationResult> validateQuery(
    QueryValidationRequest request,
  ) async {
    if (request.kind != SignalKind.metrics) {
      return QueryValidationResult.invalid([
        'Prometheus validates metrics expressions only.',
      ]);
    }
    if (request.expression.trim().isEmpty) {
      return QueryValidationResult.invalid(['Query expression is empty.']);
    }

    try {
      final response = await getValidationResponse(
        '/api/v1/parse_query',
        {'query': request.expression},
      );
      if (response.statusCode == 404 ||
          response.statusCode == 405 ||
          response.statusCode == 501) {
        return QueryValidationResult.unsupported(
          'This Prometheus server does not expose its query parser endpoint.',
        );
      }
      if (response.statusCode == 400 || response.statusCode == 422) {
        return QueryValidationResult.invalid([
          'Prometheus rejected the PromQL expression.',
        ]);
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        return QueryValidationResult.unavailable(
          'Prometheus query validation is not authorized.',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return QueryValidationResult.unavailable(
          'Prometheus query validation returned HTTP ${response.statusCode}.',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return QueryValidationResult.unavailable(
          'Prometheus returned an unexpected validation response.',
        );
      }
      if (decoded['status'] == 'success' && decoded.containsKey('data')) {
        return QueryValidationResult.valid(
          normalizedExpression: request.expression.trim(),
        );
      }
      if (decoded['status'] == 'error' &&
          decoded['errorType'] == 'bad_data') {
        return QueryValidationResult.invalid([
          'Prometheus rejected the PromQL expression.',
        ]);
      }
      return QueryValidationResult.unavailable(
        'Prometheus could not determine whether the expression is valid.',
      );
    } on FormatException {
      return QueryValidationResult.unavailable(
        'Prometheus returned an unreadable validation response.',
      );
    } on http.ClientException {
      return QueryValidationResult.unavailable(
        'Prometheus query validation is unreachable.',
      );
    } catch (_) {
      return QueryValidationResult.unavailable(
        'Prometheus query validation is unavailable.',
      );
    }
  }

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
