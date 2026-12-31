import 'dart:async';

import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';
import 'package:test/test.dart';

void main() {
  const request = QueryValidationRequest(
    kind: SignalKind.metrics,
    expression: 'sum(rate(requests[5m]))',
  );

  test('caches definitive results for their configured TTL', () async {
    var now = DateTime.utc(2026, 1, 1);
    var calls = 0;
    final cache = QueryValidationCache(
      validTtl: const Duration(minutes: 2),
      clock: () => now,
    );

    Future<QueryValidationResult> validate() async {
      calls++;
      return QueryValidationResult.valid(normalizedExpression: 'normalized');
    }

    final first = await cache.validate(
      providerId: 'prom',
      request: request,
      validate: validate,
    );
    final second = await cache.validate(
      providerId: 'prom',
      request: request,
      validate: validate,
    );
    expect(first.normalizedExpression, 'normalized');
    expect(second.normalizedExpression, 'normalized');
    expect(calls, 1);

    now = now.add(const Duration(minutes: 3));
    await cache.validate(providerId: 'prom', request: request, validate: validate);
    expect(calls, 2);
  });

  test('does not cache unavailable or unsupported results', () async {
    final cache = QueryValidationCache();
    var calls = 0;
    Future<QueryValidationResult> validate() async {
      calls++;
      return QueryValidationResult.unavailable('temporarily down');
    }

    await cache.validate(providerId: 'prom', request: request, validate: validate);
    await cache.validate(providerId: 'prom', request: request, validate: validate);
    expect(calls, 2);
  });

  test('coalesces concurrent validation for the same key', () async {
    final cache = QueryValidationCache();
    final gate = Completer<QueryValidationResult>();
    var calls = 0;

    Future<QueryValidationResult> validate() {
      calls++;
      return gate.future;
    }

    final first = cache.validate(
      providerId: 'prom',
      request: request,
      validate: validate,
    );
    final second = cache.validate(
      providerId: 'prom',
      request: request,
      validate: validate,
    );
    expect(calls, 1);
    gate.complete(QueryValidationResult.valid());
    await Future.wait([first, second]);
  });

  test('bounds entries and evicts least recently used result', () async {
    final cache = QueryValidationCache(maxEntries: 2);
    Future<QueryValidationResult> valid() async => QueryValidationResult.valid();

    QueryValidationRequest query(String expression) =>
        QueryValidationRequest(kind: SignalKind.metrics, expression: expression);

    await cache.validate(providerId: 'prom', request: query('a'), validate: valid);
    await cache.validate(providerId: 'prom', request: query('b'), validate: valid);
    // Touch a, making b the least recently used.
    await cache.validate(providerId: 'prom', request: query('a'), validate: valid);
    await cache.validate(providerId: 'prom', request: query('c'), validate: valid);
    expect(cache.length, 2);

    var bCalls = 0;
    await cache.validate(
      providerId: 'prom',
      request: query('b'),
      validate: () async {
        bCalls++;
        return QueryValidationResult.valid();
      },
    );
    expect(bCalls, 1);
  });

  test('clear prevents in-flight result from repopulating cache', () async {
    final cache = QueryValidationCache();
    final gate = Completer<QueryValidationResult>();
    final pending = cache.validate(
      providerId: 'prom',
      request: request,
      validate: () => gate.future,
    );
    cache.clear();
    gate.complete(QueryValidationResult.valid());
    await pending;
    expect(cache.length, 0);
  });

  test('provider id and signal kind isolate cache entries', () async {
    final cache = QueryValidationCache();
    var calls = 0;
    Future<QueryValidationResult> validate() async {
      calls++;
      return QueryValidationResult.valid();
    }

    await cache.validate(providerId: 'prom-a', request: request, validate: validate);
    await cache.validate(providerId: 'prom-b', request: request, validate: validate);
    await cache.validate(
      providerId: 'prom-a',
      request: const QueryValidationRequest(
        kind: SignalKind.logs,
        expression: request.expression,
      ),
      validate: validate,
    );
    expect(calls, 3);
  });
}
