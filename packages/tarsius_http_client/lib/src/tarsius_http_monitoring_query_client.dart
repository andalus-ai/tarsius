import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:tarsius_core/tarsius_core.dart';

/// Supplies a current access token for each request. The host owns refresh,
/// secure storage and session lifecycle; tokens are never persisted here.
typedef AccessTokenProvider = Future<String?> Function();

/// Safe, structured failure returned by the Tarsius HTTP query API.
class MonitoringApiException implements Exception {
  const MonitoringApiException({
    required this.code,
    this.statusCode,
    this.retryable = false,
  });

  final String code;
  final int? statusCode;
  final bool retryable;

  @override
  String toString() =>
      'MonitoringApiException($code'
      '${statusCode == null ? '' : ', HTTP $statusCode'})';
}

/// HTTP implementation of [MonitoringQueryClient].
///
/// The API routes and JSON envelopes are a versioned client contract; a
/// compatible server gateway must implement them and enforce authorization
/// for every requested scope/provider. A client-supplied scope is not an
/// authorization credential.
class TarsiusHttpMonitoringQueryClient implements MonitoringQueryClient {
  TarsiusHttpMonitoringQueryClient({
    required Uri baseUri,
    required AccessTokenProvider accessTokenProvider,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 30),
    this.maxResponseBytes = 8 * 1024 * 1024,
  }) : _baseUri = baseUri,
       _accessTokenProvider = accessTokenProvider,
       _client = httpClient ?? http.Client(),
       _ownsClient = httpClient == null {
    if (!baseUri.hasScheme || !baseUri.hasAuthority) {
      throw ArgumentError.value(baseUri, 'baseUri', 'Must be an absolute URI');
    }
    if (maxResponseBytes <= 0) {
      throw ArgumentError.value(maxResponseBytes, 'maxResponseBytes');
    }
  }

  final Uri _baseUri;
  final AccessTokenProvider _accessTokenProvider;
  final http.Client _client;
  final bool _ownsClient;
  final Duration timeout;
  final int maxResponseBytes;

  static const _metricsPath = '/api/v1/telemetry/metrics:query';
  static const _logsPath = '/api/v1/telemetry/logs:query';
  static const _tracesPath = '/api/v1/telemetry/traces:query';

  Uri _endpoint(String path) {
    final basePath = _baseUri.path.endsWith('/')
        ? _baseUri.path.substring(0, _baseUri.path.length - 1)
        : _baseUri.path;
    return _baseUri.replace(
      path: '$basePath$path',
      query: null,
      fragment: null,
    );
  }

  Future<Map<String, dynamic>> _post(
    String path,
    TarsiusScope scope,
    Map<String, Object?> query,
    String? providerId,
  ) async {
    String? token;
    try {
      token = await _accessTokenProvider().timeout(timeout);
    } on TimeoutException {
      throw const MonitoringApiException(
        code: 'credential_timeout',
        retryable: true,
      );
    }
    if (token == null || token.trim().isEmpty) {
      throw const MonitoringApiException(code: 'missing_credentials');
    }

    final payload = <String, Object?>{
      'scope': scope.toJson(),
      'query': query,
      if (providerId != null) 'providerId': providerId,
    };

    late http.Response response;
    try {
      response = await _client
          .post(
            _endpoint(path),
            headers: {
              'accept': 'application/json',
              'content-type': 'application/json; charset=utf-8',
              'authorization': 'Bearer $token',
            },
            body: jsonEncode(payload),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const MonitoringApiException(
        code: 'request_timeout',
        retryable: true,
      );
    } on http.ClientException {
      throw const MonitoringApiException(
        code: 'transport_failure',
        retryable: true,
      );
    }

    if (response.bodyBytes.length > maxResponseBytes) {
      throw const MonitoringApiException(code: 'response_too_large');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final status = response.statusCode;
      throw MonitoringApiException(
        code: switch (status) {
          400 => 'invalid_query',
          401 => 'unauthenticated',
          403 => 'forbidden',
          404 => 'query_endpoint_not_found',
          429 => 'rate_limited',
          >= 500 => 'server_failure',
          _ => 'http_failure',
        },
        statusCode: status,
        retryable: status == 408 || status == 429 || status >= 500,
      );
    }

    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Expected JSON object');
      }
      return decoded;
    } on FormatException {
      throw const MonitoringApiException(code: 'invalid_response');
    }
  }

  Map<String, Object?> _range(TimeRange range) => {
    'from': range.from.toUtc().toIso8601String(),
    'to': range.to.toUtc().toIso8601String(),
  };

  @override
  Future<MetricsResult> queryMetrics({
    required TarsiusScope scope,
    required MetricsQuery query,
    String? providerId,
  }) async {
    final json = await _post(_metricsPath, scope, {
      'expression': query.expression,
      'range': _range(query.range),
      'stepSeconds': query.step.inSeconds,
    }, providerId);
    final rows = json['series'];
    if (rows is! List)
      throw const MonitoringApiException(code: 'invalid_response');
    try {
      return MetricsResult(
        elapsed: Duration(
          milliseconds: (json['elapsedMs'] as num?)?.toInt() ?? 0,
        ),
        series: rows
            .map((row) {
              final item = row as Map<String, dynamic>;
              final labels = _stringMap(item['labels']);
              final points = (item['points'] as List)
                  .map((point) {
                    final p = point as Map<String, dynamic>;
                    return DataPoint(
                      DateTime.parse(p['time'] as String),
                      (p['value'] as num).toDouble(),
                    );
                  })
                  .toList(growable: false);
              return Series(
                name: item['name'] as String,
                labels: labels,
                points: points,
              );
            })
            .toList(growable: false),
      );
    } on Object {
      throw const MonitoringApiException(code: 'invalid_response');
    }
  }

  @override
  Future<LogsResult> queryLogs({
    required TarsiusScope scope,
    required LogsQuery query,
    String? providerId,
  }) async {
    final json = await _post(_logsPath, scope, {
      'expression': query.expression,
      'range': _range(query.range),
      'limit': query.limit,
    }, providerId);
    final rows = json['entries'];
    if (rows is! List)
      throw const MonitoringApiException(code: 'invalid_response');
    try {
      return LogsResult(
        elapsed: Duration(
          milliseconds: (json['elapsedMs'] as num?)?.toInt() ?? 0,
        ),
        entries: rows
            .map((row) {
              final item = row as Map<String, dynamic>;
              return LogEntry(
                time: DateTime.parse(item['time'] as String),
                line: item['line'] as String,
                level: LogLevel.values.byName(item['level'] as String),
                labels: _stringMap(item['labels']),
              );
            })
            .toList(growable: false),
      );
    } on Object {
      throw const MonitoringApiException(code: 'invalid_response');
    }
  }

  @override
  Future<TracesResult> queryTraces({
    required TarsiusScope scope,
    required TracesQuery query,
    String? providerId,
  }) async {
    final json = await _post(_tracesPath, scope, {
      'service': query.service,
      'range': _range(query.range),
      'limit': query.limit,
    }, providerId);
    final rows = json['traces'];
    if (rows is! List)
      throw const MonitoringApiException(code: 'invalid_response');
    try {
      return TracesResult(
        elapsed: Duration(
          milliseconds: (json['elapsedMs'] as num?)?.toInt() ?? 0,
        ),
        traces: rows
            .map((row) {
              final item = row as Map<String, dynamic>;
              return TraceSummary(
                traceId: item['traceId'] as String,
                rootService: item['rootService'] as String,
                rootName: item['rootName'] as String,
                start: DateTime.parse(item['start'] as String),
                duration: Duration(
                  microseconds: (item['durationMicros'] as num).toInt(),
                ),
              );
            })
            .toList(growable: false),
      );
    } on Object {
      throw const MonitoringApiException(code: 'invalid_response');
    }
  }

  Map<String, String> _stringMap(Object? value) {
    if (value == null) return const {};
    if (value is! Map) throw const FormatException('Expected string map');
    return value.map((key, item) => MapEntry(key as String, item as String));
  }

  /// Closes the underlying client only when this adapter created it.
  void close() {
    if (_ownsClient) _client.close();
  }
}
