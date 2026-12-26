import 'queries.dart';

/// Provider-owned query validation without requiring query execution.
enum QueryValidationStatus { valid, invalid, unsupported, unavailable }

/// The minimum provider-neutral input needed to validate a stored query.
///
/// Credentials, tenant data, time ranges and query execution parameters are
/// intentionally excluded. Providers that need backend context should obtain
/// it from their own configuration and must not expose secrets in diagnostics.
class QueryValidationRequest {
  const QueryValidationRequest({
    required this.kind,
    required this.expression,
  });

  final SignalKind kind;
  final String expression;
}

/// Result of provider-side validation.
///
/// [unsupported] means the adapter has no validator; [unavailable] means a
/// validator exists but could not complete (for example, a backend validator
/// was unreachable). Neither state means that the expression is invalid.
class QueryValidationResult {
  const QueryValidationResult({
    required this.status,
    this.diagnostics = const [],
    this.normalizedExpression,
  });

  final QueryValidationStatus status;
  final List<String> diagnostics;
  final String? normalizedExpression;

  bool get isValid => status == QueryValidationStatus.valid;

  factory QueryValidationResult.valid({
    String? normalizedExpression,
    List<String> diagnostics = const [],
  }) =>
      QueryValidationResult(
        status: QueryValidationStatus.valid,
        normalizedExpression: normalizedExpression,
        diagnostics: List.unmodifiable(diagnostics),
      );

  factory QueryValidationResult.invalid(List<String> diagnostics) =>
      QueryValidationResult(
        status: QueryValidationStatus.invalid,
        diagnostics: List.unmodifiable(diagnostics),
      );

  factory QueryValidationResult.unsupported([String? diagnostic]) =>
      QueryValidationResult(
        status: QueryValidationStatus.unsupported,
        diagnostics: diagnostic == null ? const [] : [diagnostic],
      );

  factory QueryValidationResult.unavailable([String? diagnostic]) =>
      QueryValidationResult(
        status: QueryValidationStatus.unavailable,
        diagnostics: diagnostic == null ? const [] : [diagnostic],
      );
}

/// Optional capability implemented by providers that can validate queries.
///
/// Implementations must not execute the requested telemetry query as a
/// validation technique. A backend syntax-check endpoint may be used when it
/// does not execute the expression; transient failures should return
/// [QueryValidationStatus.unavailable].
abstract interface class QueryValidationProvider {
  Future<QueryValidationResult> validateQuery(QueryValidationRequest request);
}
