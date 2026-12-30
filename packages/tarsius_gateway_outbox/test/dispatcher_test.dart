import 'dart:async';

import 'package:test/test.dart';
import 'package:tarsius_gateway_outbox/tarsius_gateway_outbox.dart';

class _Store implements GatewayOutboxStore {
  _Store(this.leases);

  final List<GatewayOutboxLease> leases;
  final settlements = <String>[];
  bool settlementResult = true;
  DateTime? retryAt;
  String? lastErrorCode;

  @override
  Future<List<GatewayOutboxLease>> claimBatch({
    required int limit,
    required DateTime now,
    required Duration leaseDuration,
  }) async => leases.take(limit).toList(growable: false);

  @override
  Future<bool> markPublished({
    required String eventId,
    required String leaseToken,
    required DateTime now,
  }) async {
    settlements.add('published:$eventId:$leaseToken');
    return settlementResult;
  }

  @override
  Future<bool> scheduleRetry({
    required String eventId,
    required String leaseToken,
    required DateTime now,
    required DateTime availableAt,
    required String errorCode,
  }) async {
    settlements.add('retry:$eventId:$leaseToken');
    retryAt = availableAt;
    lastErrorCode = errorCode;
    return settlementResult;
  }

  @override
  Future<bool> markDeadLetter({
    required String eventId,
    required String leaseToken,
    required DateTime now,
    required String errorCode,
  }) async {
    settlements.add('dead:$eventId:$leaseToken');
    lastErrorCode = errorCode;
    return settlementResult;
  }
}

class _Publisher implements GatewayOutboxPublisher {
  _Publisher(this.publishEvent);

  final Future<void> Function(
    GatewayOutboxEvent event, {
    required DateTime deadline,
  })
  publishEvent;
  final publishedIds = <String>[];

  @override
  Future<void> publish(
    GatewayOutboxEvent event, {
    required DateTime deadline,
  }) async {
    publishedIds.add(event.eventId);
    await publishEvent(event, deadline: deadline);
  }
}

GatewayOutboxLease _lease({
  String id = 'event-1',
  int attempt = 1,
  String token = 'lease-1',
}) {
  final now = DateTime.utc(2026, 1, 1);
  return GatewayOutboxLease(
    event: GatewayOutboxEvent(
      eventId: id,
      eventType: 'principal.provisioned',
      aggregateType: 'principal',
      aggregateKey: const {'principalId': 'principal-1'},
      actorId: 'admin-1',
      occurredAt: now,
      payload: const {'revision': 1},
      createdAt: now,
    ),
    attempt: attempt,
    leaseToken: token,
    leaseUntil: now.add(const Duration(seconds: 45)),
  );
}

void main() {
  final now = DateTime.utc(2026, 1, 1, 12);

  test('publishes and acknowledges a successfully delivered event', () async {
    final store = _Store([_lease()]);
    final publisher = _Publisher((_, {required DateTime deadline}) async {});
    final dispatcher = GatewayOutboxDispatcher(
      store: store,
      publisher: publisher,
      clock: () => now,
    );

    final result = await dispatcher.dispatchOnce();

    expect(result.claimed, 1);
    expect(result.published, 1);
    expect(result.retryScheduled, 0);
    expect(result.deadLettered, 0);
    expect(result.leaseLost, 0);
    expect(publisher.publishedIds, ['event-1']);
    expect(store.settlements, ['published:event-1:lease-1']);
  });

  test(
    'schedules a transient failure with capped exponential backoff',
    () async {
      final store = _Store([_lease(attempt: 2)]);
      final publisher = _Publisher(
        (_, {required DateTime deadline}) async =>
            throw GatewayOutboxPublishException(code: 'broker_unavailable'),
      );
      final dispatcher = GatewayOutboxDispatcher(
        store: store,
        publisher: publisher,
        options: const GatewayOutboxDispatcherOptions(
          retryPolicy: GatewayOutboxRetryPolicy(
            initialDelay: Duration(seconds: 3),
            maxDelay: Duration(seconds: 10),
          ),
        ),
        clock: () => now,
      );

      final result = await dispatcher.dispatchOnce();

      expect(result.retryScheduled, 1);
      expect(store.retryAt, now.add(const Duration(seconds: 6)));
      expect(store.lastErrorCode, 'broker_unavailable');
    },
  );

  test('dead-letters a non-retryable publisher failure immediately', () async {
    final store = _Store([_lease()]);
    final publisher = _Publisher(
      (_, {required DateTime deadline}) async =>
          throw GatewayOutboxPublishException(
            code: 'invalid_destination',
            retryable: false,
          ),
    );
    final dispatcher = GatewayOutboxDispatcher(
      store: store,
      publisher: publisher,
      clock: () => now,
    );

    final result = await dispatcher.dispatchOnce();

    expect(result.deadLettered, 1);
    expect(result.retryScheduled, 0);
    expect(store.settlements.single, 'dead:event-1:lease-1');
    expect(store.lastErrorCode, 'invalid_destination');
  });

  test('dead-letters after the configured maximum attempt', () async {
    final store = _Store([_lease(attempt: 3)]);
    final publisher = _Publisher(
      (_, {required DateTime deadline}) async =>
          throw StateError('must not persist this message'),
    );
    final dispatcher = GatewayOutboxDispatcher(
      store: store,
      publisher: publisher,
      options: const GatewayOutboxDispatcherOptions(
        retryPolicy: GatewayOutboxRetryPolicy(maxAttempts: 3),
      ),
      clock: () => now,
    );

    final result = await dispatcher.dispatchOnce();

    expect(result.deadLettered, 1);
    expect(store.lastErrorCode, 'publish_failed');
  });

  test('counts a stale lease instead of acknowledging it', () async {
    final store = _Store([_lease()])..settlementResult = false;
    final publisher = _Publisher((_, {required DateTime deadline}) async {});
    final dispatcher = GatewayOutboxDispatcher(
      store: store,
      publisher: publisher,
      clock: () => now,
    );

    final result = await dispatcher.dispatchOnce();

    expect(result.published, 0);
    expect(result.leaseLost, 1);
  });

  test('bounds each claimed batch by configured size', () async {
    final store = _Store([
      _lease(id: 'one'),
      _lease(id: 'two', token: 'lease-2'),
      _lease(id: 'three', token: 'lease-3'),
    ]);
    final publisher = _Publisher((_, {required DateTime deadline}) async {});
    final dispatcher = GatewayOutboxDispatcher(
      store: store,
      publisher: publisher,
      options: const GatewayOutboxDispatcherOptions(batchSize: 2),
      clock: () => now,
    );

    final result = await dispatcher.dispatchOnce();

    expect(result.claimed, 2);
    expect(publisher.publishedIds, ['one', 'two']);
  });

  test('retry delay doubles and stops at the configured cap', () {
    const policy = GatewayOutboxRetryPolicy(
      initialDelay: Duration(seconds: 2),
      maxDelay: Duration(seconds: 7),
    );

    expect(policy.delayForAttempt(1), const Duration(seconds: 2));
    expect(policy.delayForAttempt(2), const Duration(seconds: 4));
    expect(policy.delayForAttempt(3), const Duration(seconds: 7));
    expect(policy.delayForAttempt(8), const Duration(seconds: 7));
  });

  test('rejects a lease that cannot cover all publish waves', () {
    expect(
      () => GatewayOutboxDispatcher(
        store: _Store([]),
        publisher: _Publisher((_, {required DateTime deadline}) async {}),
        options: const GatewayOutboxDispatcherOptions(
          batchSize: 25,
          parallelism: 5,
          leaseDuration: Duration(seconds: 65),
          publishTimeout: Duration(seconds: 10),
          leaseSafetyMargin: Duration(seconds: 15),
        ),
      ),
      throwsArgumentError,
    );
  });

  test(
    'publishes concurrently without exceeding configured parallelism',
    () async {
      var active = 0;
      var maximumActive = 0;
      final firstWaveStarted = Completer<void>();
      final store = _Store([
        _lease(id: 'one'),
        _lease(id: 'two', token: 'lease-2'),
        _lease(id: 'three', token: 'lease-3'),
        _lease(id: 'four', token: 'lease-4'),
        _lease(id: 'five', token: 'lease-5'),
        _lease(id: 'six', token: 'lease-6'),
        _lease(id: 'seven', token: 'lease-7'),
      ]);
      final publisher = _Publisher((_, {required DateTime deadline}) async {
        active++;
        if (active > maximumActive) maximumActive = active;
        if (active == 3 && !firstWaveStarted.isCompleted) {
          firstWaveStarted.complete();
        }
        await Future.delayed(const Duration(milliseconds: 5));
        active--;
      });
      final dispatcher = GatewayOutboxDispatcher(
        store: store,
        publisher: publisher,
        options: const GatewayOutboxDispatcherOptions(
          batchSize: 7,
          parallelism: 3,
          leaseDuration: Duration(seconds: 1),
          publishTimeout: Duration(milliseconds: 50),
          leaseSafetyMargin: Duration(milliseconds: 50),
        ),
        clock: () => now,
      );

      final result = await dispatcher.dispatchOnce();

      await firstWaveStarted.future;
      expect(result.published, 7);
      expect(maximumActive, 3);
    },
  );
}
