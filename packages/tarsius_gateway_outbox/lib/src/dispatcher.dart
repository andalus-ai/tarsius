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
