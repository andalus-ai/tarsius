import 'package:tarsius_core/tarsius_core.dart';

import 'errors.dart';

/// Resolves providers by id, or by capability using the `@metrics`, `@logs`,
/// `@traces` aliases (first registered provider wins = "primary").
class ProviderRegistry {
  ProviderRegistry(Iterable<TelemetryProvider> providers)
    : _providers = List.unmodifiable(providers);

  final List<TelemetryProvider> _providers;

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
    if (p == null)
      throw ProviderException('Provider "$target" is not registered.');
    if (p is! T) {
      throw ProviderException(
        'Provider "${p.config.name}" does not support this signal.',
      );
    }
    return p as T;
  }

  void closeAll() {
    for (final p in _providers) {
      p.close();
    }
  }
}
