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
  Future<void> publish(
    GatewayOutboxEvent event, {
    required DateTime deadline,
  });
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
