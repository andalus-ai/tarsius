import 'dart:async';
import 'dart:convert';

import 'package:tarsius_core/tarsius_core.dart';
import 'package:http/http.dart' as http;

import 'errors.dart';
import 'provider_execution_context.dart';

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

  /// Sends a bounded, non-executing provider validation request.
  ///
  /// The response is returned without normal query error mapping so adapters
  /// can distinguish unsupported endpoints from invalid expressions. Callers
  /// must never include response bodies or request URLs in diagnostics.
  Future<http.Response> getValidationResponse(
    String path,
    Map<String, String> query,
  ) =>
      _client
          .get(buildUri(path, query), headers: _headers)
          .timeout(const Duration(seconds: 8));
  /// Calls a provider's non-executing syntax endpoint.
  ///
  /// Response bodies are never copied into diagnostics because they can
  /// contain query fragments, tenant identifiers or proxy details.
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

  Future<String> getText(String path, [Map<String, String>? query]) =>
      _getText(path, query);

  /// Sends a request that can be aborted independently of other requests made
  /// through the shared client. Never closes the client to cancel one query.
  Future<String> getTextWithContext(
    String path,
    ProviderExecutionContext context, [
    Map<String, String>? query,
  ]) =>
      _getText(path, query, context: context);

  Future<String> _getText(
    String path,
    Map<String, String>? query, {
    ProviderExecutionContext? context,
  }) async {
    if (context == null) {
      final response = await _client
          .get(buildUri(path, query), headers: _headers)
          .timeout(const Duration(seconds: 15));
      return _decodeResponse(response.statusCode, response.body);
    }

    context.throwIfCancelled();
    final abort = Completer<void>();
    void requestAbort() {
      if (!abort.isCompleted) abort.complete();
    }

    final subscription = context.cancellation.listen((_) => requestAbort());
    if (context.isCancelled || context.remaining == Duration.zero) {
      requestAbort();
    }
    final timeout = Timer(context.remaining, requestAbort);
    try {
      final request = http.AbortableRequest(
        'GET',
        buildUri(path, query),
        abortTrigger: abort.future,
      )..headers.addAll(_headers);
      try {
        final response = await _client.send(request);
        final body = await response.stream.bytesToString();
        context.throwIfCancelled();
        return _decodeResponse(response.statusCode, body);
      } on http.RequestAbortedException {
        context.throwIfCancelled();
        throw ProviderException('${config.name}: HTTP request aborted.');
      }
    } finally {
      timeout.cancel();
      await subscription.cancel();
    }
  }

  String _decodeResponse(int statusCode, String body) {
    if (statusCode < 200 || statusCode >= 300) {
      final excerpt = body.length > 200 ? body.substring(0, 200) : body;
      throw ProviderException('${config.name}: HTTP $statusCode $excerpt');
    }
    return body;
  }

  Future<Map<String, dynamic>> getJson(
    String path, [
    Map<String, String>? query,
  ]) async {
    return _decodeJson(await getText(path, query));
  }

  Future<Map<String, dynamic>> getJsonWithContext(
    String path,
    ProviderExecutionContext context, [
    Map<String, String>? query,
  ]) async {
    return _decodeJson(await getTextWithContext(path, context, query));
  }

  Map<String, dynamic> _decodeJson(String body) {
    final decoded = jsonDecode(body);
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
