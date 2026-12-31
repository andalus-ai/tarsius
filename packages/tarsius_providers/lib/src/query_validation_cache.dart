import 'dart:collection';

import 'package:tarsius_core/tarsius_core.dart';

/// Bounded, registry-local cache for deterministic provider syntax results.
///
/// Only definitive syntax outcomes are cached. Unsupported and unavailable
/// results are deliberately retried so transient failures and newly enabled
/// backend capabilities are not hidden. The cache is scoped to one registry
/// instance and never persists expressions or results to disk.
class QueryValidationCache {
  QueryValidationCache({
    this.validTtl = const Duration(minutes: 5),
    this.invalidTtl = const Duration(seconds: 30),
    this.maxEntries = 256,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    if (validTtl <= Duration.zero ||
        invalidTtl <= Duration.zero ||
        maxEntries < 1) {
      throw ArgumentError('Cache TTLs and maxEntries must be positive.');
    }
  }

  final Duration validTtl;
  final Duration invalidTtl;
  final int maxEntries;
  final DateTime Function() _clock;

  final LinkedHashMap<String, _CacheEntry> _entries =
      LinkedHashMap<String, _CacheEntry>();
  final Map<String, Future<QueryValidationResult>> _inFlight = {};
  int _generation = 0;

  int get length {
    _purgeExpired();
    return _entries.length;
  }

  Future<QueryValidationResult> validate({
    required String providerId,
    required QueryValidationRequest request,
    required Future<QueryValidationResult> Function() validate,
  }) async {
    final key = _key(providerId, request);
    _purgeExpired();

    final cached = _entries.remove(key);
    if (cached != null) {
      _entries[key] = cached;
      return cached.result;
    }

    final pending = _inFlight[key];
    if (pending != null) return pending;

    final generation = _generation;
    final future = validate();
    _inFlight[key] = future;
    try {
      final result = await future;
      final ttl = switch (result.status) {
        QueryValidationStatus.valid => validTtl,
        QueryValidationStatus.invalid => invalidTtl,
        QueryValidationStatus.unsupported ||
        QueryValidationStatus.unavailable => null,
      };
      if (ttl != null && generation == _generation) {
        _entries[key] = _CacheEntry(
          result: result,
          expiresAt: _clock().add(ttl),
        );
        while (_entries.length > maxEntries) {
          _entries.remove(_entries.keys.first);
        }
      }
      return result;
    } finally {
      if (identical(_inFlight[key], future)) _inFlight.remove(key);
    }
  }

  void clear() {
    _generation++;
    _entries.clear();
    _inFlight.clear();
    // Existing callers still receive their result, but a request started
    // before clear() cannot repopulate the cache afterward.
  }

  void _purgeExpired() {
    final now = _clock();
    _entries.removeWhere((_, entry) => !entry.expiresAt.isAfter(now));
  }

  String _key(String providerId, QueryValidationRequest request) =>
      '${providerId}\u0000${request.kind.name}\u0000${request.expression}';
}

class _CacheEntry {
  const _CacheEntry({required this.result, required this.expiresAt});

  final QueryValidationResult result;
  final DateTime expiresAt;
}
