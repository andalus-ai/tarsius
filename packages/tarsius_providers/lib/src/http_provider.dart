import 'dart:convert';

import 'package:tarsius_core/tarsius_core.dart';
import 'package:http/http.dart' as http;

import 'errors.dart';

/// Shared HTTP plumbing: URL building, auth header, error mapping, health.
abstract class HttpTelemetryProvider implements TelemetryProvider {
  HttpTelemetryProvider(this.config, {http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  @override
  final ProviderConfig config;
  final http.Client _client;
  final bool _ownsClient;

  /// Cheap request that proves the backend is reachable.
  Future<void> probe();

  Uri buildUri(String path, [Map<String, String>? query]) {
    final base = Uri.parse(config.baseUrl);
    final prefix = base.path.replaceAll(RegExp(r'/+$'), '');
    return base.replace(path: '$prefix$path', queryParameters: query);
  }

  Map<String, String> get _headers => {
    'Accept': 'application/json',
    if ((config.bearerToken ?? '').isNotEmpty)
      'Authorization': 'Bearer ${config.bearerToken}',
  };

  /// Calls a provider's non-executing syntax endpoint.
  ///
  /// Only status and a small, documented response envelope are interpreted.
  /// Backend response bodies are never copied into diagnostics because they
  /// can contain query fragments, tenant identifiers or proxy details.
  Future<QueryValidationResult> validateWithEndpoint(
    String path,
    String expression, {
    required bool responseHasFormattedExpression,
  }) async {
    try {
      final response = await _client
          .post(
            buildUri(path),
            headers: {
              ..._headers,
              'Content-Type': 'application/x-www-form-urlencoded',
            },
            body: {'query': expression},
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 404 || response.statusCode == 405) {
        return QueryValidationResult.unsupported(
          'The configured backend does not expose its query parser endpoint.',
        );
      }
      if (response.statusCode == 400 || response.statusCode == 422) {
        return QueryValidationResult.invalid([
          'The backend rejected the query expression.',
        ]);
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return QueryValidationResult.unavailable(
          'The backend query validator returned HTTP ${response.statusCode}.',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> ||
          decoded['status'] != 'success' ||
          !decoded.containsKey('data')) {
        return QueryValidationResult.unavailable(
          'The backend returned an unrecognized query validation response.',
        );
      }
      final normalized = responseHasFormattedExpression &&
              decoded['data'] is String
          ? decoded['data'] as String
          : null;
      return QueryValidationResult.valid(
        normalizedExpression: normalized,
      );
    } on FormatException {
      return QueryValidationResult.unavailable(
        'The backend returned malformed validation data.',
      );
    } catch (_) {
      return QueryValidationResult.unavailable(
        'The backend query validator could not be reached.',
      );
    }
  }

  Future<String> getText(String path, [Map<String, String>? query]) async {
    final res = await _client
        .get(buildUri(path, query), headers: _headers)
        .timeout(const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final body = res.body.length > 200
          ? res.body.substring(0, 200)
          : res.body;
      throw ProviderException('${config.name}: HTTP ${res.statusCode} $body');
    }
    return res.body;
  }

  Future<Map<String, dynamic>> getJson(
    String path, [
    Map<String, String>? query,
  ]) async {
    final decoded = jsonDecode(await getText(path, query));
    if (decoded is! Map<String, dynamic>) {
      throw ProviderException('${config.name}: unexpected response shape');
    }
    return decoded;
  }

  @override
  Future<ConnectionStatus> checkConnection() async {
    final sw = Stopwatch()..start();
    try {
      await probe();
      return ConnectionStatus(
        state: HealthState.up,
        checkedAt: DateTime.now(),
        latency: sw.elapsed,
      );
    } catch (e) {
      return ConnectionStatus(
        state: HealthState.down,
        checkedAt: DateTime.now(),
        message: '$e',
      );
    }
  }

  @override
  void close() {
    if (_ownsClient) _client.close();
  }
}
