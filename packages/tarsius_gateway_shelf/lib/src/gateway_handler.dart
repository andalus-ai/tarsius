import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_gateway/tarsius_gateway.dart';

import 'disconnect_signal.dart';

/// Shelf HTTP binding for [MonitoringQueryGateway].
///
/// Mount this handler at the application root. It owns only HTTP parsing,
/// bounded request bodies, response serialization and safe status mapping.
/// Authentication, authorization, provider selection and auditing remain in
/// the application service and its deployment-supplied adapters.
class TarsiusGatewayHandler {
  TarsiusGatewayHandler(
    this.gateway, {
    this.maxRequestBytes = 64 * 1024,
    this.maxProviderIdLength = 128,
    this.maxResponseBytes = 8 * 1024 * 1024,
  }) {
    if (maxRequestBytes <= 0) {
      throw ArgumentError.value(maxRequestBytes, 'maxRequestBytes');
    }
    if (maxProviderIdLength <= 0) {
      throw ArgumentError.value(maxProviderIdLength, 'maxProviderIdLength');
    }
    if (maxResponseBytes <= 0) {
      throw ArgumentError.value(maxResponseBytes, 'maxResponseBytes');
    }
  }

  final MonitoringQueryGateway gateway;
  final int maxRequestBytes;
  final int maxProviderIdLength;
  final int maxResponseBytes;

  static const _metricsPath = '/api/v1/telemetry/metrics:query';
  static const _logsPath = '/api/v1/telemetry/logs:query';
  static const _tracesPath = '/api/v1/telemetry/traces:query';

  Future<Response> call(Request request) async {
    if (request.method != 'POST') {
      return _error(405, 'method_not_allowed');
    }

    final path = request.requestedUri.path;
    if (path != _metricsPath && path != _logsPath && path != _tracesPath) {
      return _error(404, 'not_found');
    }

    final contentType = request.headers['content-type'] ?? '';
    if (contentType.split(';').first.trim().toLowerCase() !=
        'application/json') {
      return _error(415, 'unsupported_media_type');
    }

    final token = _bearerToken(request.headers['authorization']);
    if (token == null) return _error(401, 'unauthenticated');

    try {
      final payload = await _readJson(request);
      final disconnect = TarsiusGatewayDisconnectSignal.fromRequest(request);
      final cancellation = disconnect?.cancellation;
      final scope = _parseScope(payload['scope']);
      final providerId = _parseProviderId(payload['providerId']);

      if (path == _metricsPath) {
        final query = _parseMetricsQuery(payload['query']);
        final result = await gateway.queryMetrics(
          bearerToken: token,
          scope: scope,
          query: query,
          providerId: providerId,
          cancellation: cancellation,
        );
        return _json(200, {
          'elapsedMs': result.elapsed.inMilliseconds,
          'series': result.series
              .map(
                (series) => {
                  'name': series.name,
                  'labels': series.labels,
                  'points': series.points
                      .map(
                        (point) => {
                          'time': point.time.toUtc().toIso8601String(),
                          'value': point.value,
                        },
                      )
                      .toList(growable: false),
                },
              )
              .toList(growable: false),
        });
      }

      if (path == _logsPath) {
        final query = _parseLogsQuery(payload['query']);
        final result = await gateway.queryLogs(
          bearerToken: token,
          scope: scope,
          query: query,
          providerId: providerId,
          cancellation: cancellation,
        );
        return _json(200, {
          'elapsedMs': result.elapsed.inMilliseconds,
          'entries': result.entries
              .map(
                (entry) => {
                  'time': entry.time.toUtc().toIso8601String(),
                  'line': entry.line,
                  'level': entry.level.name,
                  'labels': entry.labels,
                },
              )
              .toList(growable: false),
        });
      }

      final query = _parseTracesQuery(payload['query']);
      final result = await gateway.queryTraces(
        bearerToken: token,
        scope: scope,
        query: query,
        providerId: providerId,
        cancellation: cancellation,
      );
      return _json(200, {
        'elapsedMs': result.elapsed.inMilliseconds,
        'traces': result.traces
            .map(
              (trace) => {
                'traceId': trace.traceId,
                'rootService': trace.rootService,
                'rootName': trace.rootName,
                'start': trace.start.toUtc().toIso8601String(),
                'durationMicros': trace.duration.inMicroseconds,
              },
            )
            .toList(growable: false),
      });
    } on _PayloadTooLarge {
      return _error(413, 'request_too_large');
    } on GatewayException catch (error) {
      return _error(error.statusCode, error.code);
    } on FormatException {
      return _error(400, 'invalid_request');
    } on TypeError {
      return _error(400, 'invalid_request');
    } on ArgumentError {
      return _error(400, 'invalid_request');
    } catch (_) {
      // Never return upstream exception text, URLs, credentials or stack data.
      return _error(500, 'internal_error');
    }
  }

  String? _bearerToken(String? header) {
    if (header == null) return null;
    final parts = header.trim().split(RegExp(r'\s+'));
    if (parts.length != 2 || parts.first.toLowerCase() != 'bearer') {
      return null;
    }
    return parts.last.trim().isEmpty ? null : parts.last;
  }

  Future<Map<String, dynamic>> _readJson(Request request) async {
    final declaredLength = request.contentLength;
    if (declaredLength != null && declaredLength > maxRequestBytes) {
      throw const _PayloadTooLarge();
    }

    final bytes = <int>[];
    await for (final chunk in request.read()) {
      if (bytes.length + chunk.length > maxRequestBytes) {
        throw const _PayloadTooLarge();
      }
      bytes.addAll(chunk);
    }
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Expected a JSON object');
    }
    return decoded;
  }

  TarsiusScope _parseScope(Object? value) {
    if (value is! Map) throw const FormatException('Invalid scope');
    return TarsiusScope(
      organizationId: _requiredString(value['organizationId'], 256),
      applicationId: _requiredString(value['applicationId'], 256),
      environmentId: _requiredString(value['environmentId'], 128),
    );
  }

  String? _parseProviderId(Object? value) {
    if (value == null) return null;
    final id = _requiredString(value, maxProviderIdLength);
    return id;
  }

  MetricsQuery _parseMetricsQuery(Object? value) {
    final map = _object(value);
    final range = _parseRange(map['range']);
    final stepSeconds = _requiredInt(map['stepSeconds'], 1, 86400);
    return MetricsQuery(
      expression: _requiredString(map['expression'], 4096, allowEmpty: false),
      range: range,
      step: Duration(seconds: stepSeconds),
    );
  }

  LogsQuery _parseLogsQuery(Object? value) {
    final map = _object(value);
    return LogsQuery(
      expression: _requiredString(map['expression'], 4096),
      range: _parseRange(map['range']),
      limit: _requiredInt(map['limit'], 1, 10000),
    );
  }

  TracesQuery _parseTracesQuery(Object? value) {
    final map = _object(value);
    return TracesQuery(
      service: _requiredString(map['service'], 512),
      range: _parseRange(map['range']),
      limit: _requiredInt(map['limit'], 1, 5000),
    );
  }

  TimeRange _parseRange(Object? value) {
    final map = _object(value);
    return TimeRange(
      from: DateTime.parse(_requiredString(map['from'], 64)).toUtc(),
      to: DateTime.parse(_requiredString(map['to'], 64)).toUtc(),
    );
  }

  Map _object(Object? value) {
    if (value is! Map) throw const FormatException('Expected object');
    return value;
  }

  String _requiredString(
    Object? value,
    int maxLength, {
    bool allowEmpty = false,
  }) {
    if (value is! String ||
        value.length > maxLength ||
        (!allowEmpty && value.trim().isEmpty)) {
      throw const FormatException('Invalid string');
    }
    return value;
  }

  int _requiredInt(Object? value, int min, int max) {
    if (value is! int || value < min || value > max) {
      throw const FormatException('Invalid integer');
    }
    return value;
  }

  Response _error(int status, String code) => _json(status, {
        'error': {'code': code},
      });

  Response _json(int status, Object body) {
    final encoded = jsonEncode(body);
    if (status == 200 && utf8.encode(encoded).length > maxResponseBytes) {
      return _json(502, {
        'error': {'code': 'response_too_large'},
      });
    }
    return Response(
      status,
      body: encoded,
      headers: const {
        'content-type': 'application/json; charset=utf-8',
        'cache-control': 'no-store',
        'x-content-type-options': 'nosniff',
      },
    );
  }
}

class _PayloadTooLarge implements Exception {
  const _PayloadTooLarge();
}
