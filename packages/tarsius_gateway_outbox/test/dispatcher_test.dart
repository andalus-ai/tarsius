import 'dart:async';

import 'outbox.dart';

/// Capped exponential retry schedule. The first failed attempt waits
/// [initialDelay], and each subsequent failure doubles the delay up to
/// [maxDelay].
class GatewayOutboxRetryPolicy {
  const GatewayOutboxRetryPolicy({
    this.maxAttempts = 10,
    this.initialDelay = const Duration(seconds: 2),
    this.maxDelay = const Duration(minutes: 5),
  });

  final int maxAttempts;
  final Duration initialDelay;
  final Duration maxDelay;

  void validate() {
    if (maxAttempts < 1 ||
        initialDelay <= Duration.zero ||
        maxDelay < initialDelay) {
      throw ArgumentError('invalid_outbox_retry_policy');
    }
  }

  Duration delayForAttempt(int attempt) {
    validate();
    if (attempt < 1) throw ArgumentError.value(attempt, 'attempt');
    var delay = initialDelay;
    for (var i = 1; i < attempt; i++) {
      if (delay.inMicroseconds >= maxDelay.inMicroseconds ~/ 2) {
        return maxDelay;
      }
      delay *= 2;
    }
    return delay > maxDelay ? maxDelay : delay;
  }
}

class GatewayOutboxDispatcherOptions {
  const GatewayOutboxDispatcherOptions({
    this.batchSize = 25,
    this.parallelism = 5,
    this.leaseDuration = const Duration(seconds: 90),
    this.publishTimeout = const Duration(seconds: 10),
    this.leaseSafetyMargin = const Duration(seconds: 15),
    this.retryPolicy = const GatewayOutboxRetryPolicy(),
  });

  final int batchSize;
  final int parallelism;
  final Duration leaseDuration;
  final Duration publishTimeout;
  final Duration leaseSafetyMargin;
  final GatewayOutboxRetryPolicy retryPolicy;

  void validate() {
    retryPolicy.validate();
    if (batchSize < 1 ||
        batchSize > 500 ||
        parallelism < 1 ||
        parallelism > 500 ||
        leaseDuration <= Duration.zero ||
        publishTimeout <= Duration.zero ||
        leaseSafetyMargin < Duration.zero) {
      throw ArgumentError('invalid_outbox_dispatcher_options');
    }

    final waves = (batchSize + parallelism - 1) ~/ parallelism;
    final requiredLeaseMicros =
        publishTimeout.inMicroseconds * waves +
        leaseSafetyMargin.inMicroseconds;
    if (leaseDuration.inMicroseconds <= requiredLeaseMicros) {
      throw ArgumentError('outbox_lease_does_not_cover_batch_budget');
    }
  }
}

class GatewayOutboxDispatchResult {
  const GatewayOutboxDispatchResult({
    required this.claimed,
    required this.published,
    required this.retryScheduled,
    required this.deadLettered,
    required this.leaseLost,
  });

  final int claimed;
  final int published;
  final int retryScheduled;
  final int deadLettered;
  final int leaseLost;
}

enum _LeaseOutcome { published, retryScheduled, deadLettered, leaseLost }

/// Executes one bounded delivery batch with bounded parallel publishing.
///
/// This class deliberately does not own a timer or process lifecycle. A host
/// scheduler calls [dispatchOnce] at its chosen cadence and owns shutdown.
/// Delivery is at-least-once: a process can publish successfully and lose its
/// lease before acknowledgement. Publishers and downstream consumers must be
/// idempotent by event ID.
class GatewayOutboxDispatcher {
  GatewayOutboxDispatcher({
    required GatewayOutboxStore store,
    required GatewayOutboxPublisher publisher,
    GatewayOutboxDispatcherOptions options =
        const GatewayOutboxDispatcherOptions(),
    DateTime Function()? clock,
  }) : _store = store,
       _publisher = publisher,
       _options = options,
       _clock = clock ?? DateTime.now {
    _options.validate();
  }

  final GatewayOutboxStore _store;
  final GatewayOutboxPublisher _publisher;
  final GatewayOutboxDispatcherOptions _options;
  final DateTime Function() _clock;

  Future<GatewayOutboxDispatchResult> dispatchOnce() async {
    final leases = await _store.claimBatch(
      limit: _options.batchSize,
      now: _clock().toUtc(),
      leaseDuration: _options.leaseDuration,
    );
    var published = 0;
    var retryScheduled = 0;
    var deadLettered = 0;
    var leaseLost = 0;

    for (
      var offset = 0;
      offset < leases.length;
      offset += _options.parallelism
    ) {
      final wave = leases.skip(offset).take(_options.parallelism);
      final outcomes = await Future.wait(wave.map(_dispatchLease));
      for (final outcome in outcomes) {
        switch (outcome) {
          case _LeaseOutcome.published:
            published++;
            break;
          case _LeaseOutcome.retryScheduled:
            retryScheduled++;
            break;
          case _LeaseOutcome.deadLettered:
            deadLettered++;
            break;
          case _LeaseOutcome.leaseLost:
            leaseLost++;
            break;
        }
      }
    }

    return GatewayOutboxDispatchResult(
      claimed: leases.length,
      published: published,
      retryScheduled: retryScheduled,
      deadLettered: deadLettered,
      leaseLost: leaseLost,
    );
  }

  Future<_LeaseOutcome> _dispatchLease(GatewayOutboxLease lease) async {
    Object? publishFailure;
    final publishStartedAt = _clock().toUtc();
    final publishDeadline = publishStartedAt.add(_options.publishTimeout);
    try {
      await _publisher
          .publish(lease.event, deadline: publishDeadline)
          .timeout(_options.publishTimeout);
    } on TimeoutException {
      publishFailure = GatewayOutboxPublishException(code: 'publish_timeout');
    } on GatewayOutboxPublishException catch (error) {
      publishFailure = error;
    } catch (_) {
      // Never persist or log raw transport exceptions; they may contain
      // provider URLs, message bodies, credentials, or customer data.
      publishFailure = GatewayOutboxPublishException(code: 'publish_failed');
    }

    final now = _clock().toUtc();
    if (publishFailure == null) {
      final acknowledged = await _store.markPublished(
        eventId: lease.event.eventId,
        leaseToken: lease.leaseToken,
        now: now,
      );
      return acknowledged ? _LeaseOutcome.published : _LeaseOutcome.leaseLost;
    }

    final failure = publishFailure as GatewayOutboxPublishException;
    if (!failure.retryable ||
        lease.attempt >= _options.retryPolicy.maxAttempts) {
      final moved = await _store.markDeadLetter(
        eventId: lease.event.eventId,
        leaseToken: lease.leaseToken,
        now: now,
        errorCode: failure.code,
      );
      return moved ? _LeaseOutcome.deadLettered : _LeaseOutcome.leaseLost;
    }

    final availableAt = now.add(
      _options.retryPolicy.delayForAttempt(lease.attempt),
    );
    final moved = await _store.scheduleRetry(
      eventId: lease.event.eventId,
      leaseToken: lease.leaseToken,
      now: now,
      availableAt: availableAt,
      errorCode: failure.code,
    );
    return moved ? _LeaseOutcome.retryScheduled : _LeaseOutcome.leaseLost;
  }
}
/// An immutable event written in the same transaction as its source mutation.
class GatewayOutboxEvent {
  GatewayOutboxEvent({
    required this.eventId,
    required this.eventType,
    required this.aggregateType,
    required Map<String, Object?> aggregateKey,
    required this.actorId,
    required this.occurredAt,
    required Map<String, Object?> payload,
    required this.createdAt,
  }) : aggregateKey = Map.unmodifiable(aggregateKey),
       payload = Map.unmodifiable(payload);

  final String eventId;
  final String eventType;
  final String aggregateType;
  final Map<String, Object?> aggregateKey;
  final String actorId;
  final DateTime occurredAt;
  final Map<String, Object?> payload;
  final DateTime createdAt;
}

/// A temporary, fenced claim on an event.
///
/// [attempt] is incremented by the store when the lease is acquired. A lease
/// token prevents a worker whose lease was reclaimed from acknowledging or
/// rescheduling another worker's delivery.
class GatewayOutboxLease {
  GatewayOutboxLease({
    required this.event,
    required this.attempt,
    required this.leaseToken,
    required this.leaseUntil,
  }) {
    if (attempt < 1) throw ArgumentError.value(attempt, 'attempt');
    if (leaseToken.trim().isEmpty) {
      throw ArgumentError.value(leaseToken, 'leaseToken');
    }
  }

  final GatewayOutboxEvent event;
  final int attempt;
  final String leaseToken;
  final DateTime leaseUntil;
}

/// Storage contract for at-least-once outbox delivery.
///
/// Implementations must claim rows atomically, support concurrent workers,
/// reclaim expired leases, and fence every settlement operation by the
/// current lease token. Event payloads are immutable; delivery state is
/// maintained separately.
abstract interface class GatewayOutboxStore {
  Future<List<GatewayOutboxLease>> claimBatch({
    required int limit,
    required DateTime now,
    required Duration leaseDuration,
  });

  /// Returns false when the lease is no longer current.
  Future<bool> markPublished({
    required String eventId,
    required String leaseToken,
    required DateTime now,
  });

  /// Returns false when the lease is no longer current.
  Future<bool> scheduleRetry({
    required String eventId,
    required String leaseToken,
    required DateTime now,
    required DateTime availableAt,
    required String errorCode,
  });

  /// Returns false when the lease is no longer current.
  Future<bool> markDeadLetter({
    required String eventId,
    required String leaseToken,
    required DateTime now,
    required String errorCode,
  });
}

/// Transport adapter. Consumers should deduplicate using [GatewayOutboxEvent.eventId].
abstract interface class GatewayOutboxPublisher {
  /// Publish before [deadline] and cancel transport work when it expires.
  /// The dispatcher also applies a local timeout as a final guard, but Dart
  /// Future.timeout cannot cancel an underlying network operation.
  Future<void> publish(GatewayOutboxEvent event, {required DateTime deadline});
}

/// A safe, bounded failure classification supplied by a publisher.
class GatewayOutboxPublishException implements Exception {
  GatewayOutboxPublishException({required this.code, this.retryable = true}) {
    if (code.trim().isEmpty || code.length > 128) {
      throw ArgumentError.value(code, 'code');
    }
  }

  final String code;
  final bool retryable;

  @override
  String toString() => 'GatewayOutboxPublishException($code)';
}
library tarsius_gateway_outbox;

export 'src/dispatcher.dart';
export 'src/outbox.dart';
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
