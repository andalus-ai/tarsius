import 'package:tarsius_core/tarsius_core.dart';

import 'errors.dart';
import 'query_validation_cache.dart';

/// Resolves providers by id, or by capability using the `@metrics`, `@logs`,
/// `@traces` aliases (first registered provider wins = "primary").
class ProviderRegistry {
  ProviderRegistry(
    Iterable<TelemetryProvider> providers, {
    QueryValidationCache? validationCache,
  })  : _providers = List.unmodifiable(providers),
        validationCache = validationCache ?? QueryValidationCache();

  final List<TelemetryProvider> _providers;

  /// Registry-scoped cache; clear it after provider configuration changes.
  final QueryValidationCache validationCache;

  void clearValidationCache() => validationCache.clear();

  List<TelemetryProvider> get all => _providers;

  TelemetryProvider? find(String id) {
    for (final p in _providers) {
      if (p.config.id == id) return p;
    }
    return null;
  }

  T require<T>(String target) {
    if (target.startsWith('@')) {
      for (final p in _providers) {
        if (p.config.type.aliasEligible && p is T) return p as T;
      }
      throw ProviderException(
        'No provider registered for ${target.substring(1)}. Add one in Providers.',
      );
    }
    final p = find(target);
    if (p == null) {
      throw ProviderException('Provider "$target" is not registered.');
    }
    if (p is! T) {
      throw ProviderException(
        'Provider "${p.config.name}" does not support this signal.',
      );
    }
    return p as T;
  }

  /// Validates a query using the selected provider's optional validation SPI.
  ///
  /// A missing validator is reported as unsupported, not as a syntax error.
  /// Validation never falls back to query execution.
  Future<QueryValidationResult> validateQuery(
    String? target,
    QueryValidationRequest request,
  ) async {
    if (request.expression.trim().isEmpty &&
        request.kind != SignalKind.traces) {
      return QueryValidationResult.invalid(['Query expression is empty.']);
    }

    final resolvedTarget = target ?? '@${request.kind.name}';
    final TelemetryProvider provider;
    try {
      provider = switch (request.kind) {
        SignalKind.metrics =>
          require<MetricsProvider>(resolvedTarget) as TelemetryProvider,
        SignalKind.logs =>
          require<LogsProvider>(resolvedTarget) as TelemetryProvider,
        SignalKind.traces =>
          require<TracesProvider>(resolvedTarget) as TelemetryProvider,
        SignalKind.events => throw ProviderException(
            'Operational event queries do not use telemetry providers.',
          ),
      };
    } on ProviderException catch (error) {
      return QueryValidationResult.invalid([error.message]);
    }

    if (provider is! QueryValidationProvider) {
      return QueryValidationResult.unsupported(
        'Provider "${provider.config.id}" does not expose query validation.',
      );
    }

    try {
      // Keep the optional capability's static type: TelemetryProvider does not
      // itself declare validateQuery.
      return await validationCache.validate(
        providerId: provider.config.id,
        request: request,
        validate: () =>
            (provider as QueryValidationProvider).validateQuery(request),
      );
    } catch (_) {
      // Do not forward arbitrary adapter exceptions: they may contain URLs,
      // credentials, request payloads or other sensitive backend details.
      return QueryValidationResult.unavailable(
        'The provider could not complete query validation.',
      );
    }
  }

  void closeAll() {
    for (final p in _providers) {
      p.close();
    }
  }
}
