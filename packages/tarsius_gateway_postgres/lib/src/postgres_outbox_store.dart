part of tarsius_gateway_postgres;

/// PostgreSQL lease store for the transport-neutral gateway outbox dispatcher.
///
/// The caller owns [pool]. Claiming uses row locks with SKIP LOCKED and each
/// settlement is fenced by the lease token and unexpired lease deadline.
class PostgresGatewayOutboxStore implements GatewayOutboxStore {
  PostgresGatewayOutboxStore({required Pool<void> pool}) : _pool = pool;

  final Pool<void> _pool;

  @override
  Future<List<GatewayOutboxLease>> claimBatch({
    required int limit,
    required DateTime now,
    required Duration leaseDuration,
  }) async {
    if (limit < 1 || limit > 500 || leaseDuration <= Duration.zero) {
      throw ArgumentError('invalid_outbox_claim');
    }
    final at = now.toUtc();
    final rows = await _pool.runTx(
      (tx) => tx.execute(
        Sql.named('''
          WITH candidates AS (
            SELECT event_id
            FROM tarsius_gateway_outbox_delivery
            WHERE (status = 'pending' AND available_at <= @now)
               OR (status = 'leased' AND lease_until <= @now)
            ORDER BY available_at, event_id
            FOR UPDATE SKIP LOCKED
            LIMIT @limit
          ),
          claimed AS (
            UPDATE tarsius_gateway_outbox_delivery d
            SET status = 'leased',
                attempts = d.attempts + 1,
                lease_token = gen_random_uuid(),
                lease_until = @leaseUntil,
                updated_at = @now
            FROM candidates c
            WHERE d.event_id = c.event_id
            RETURNING d.event_id, d.attempts, d.lease_token, d.lease_until
          )
          SELECT
            e.event_id::text AS event_id,
            e.event_type,
            e.aggregate_type,
            e.aggregate_key::text AS aggregate_key,
            e.actor_id,
            e.occurred_at,
            e.payload::text AS payload,
            e.created_at,
            c.attempts,
            c.lease_token::text AS lease_token,
            c.lease_until
          FROM claimed c
          JOIN tarsius_gateway_audit_outbox e ON e.event_id = c.event_id
          ORDER BY e.created_at, e.event_id
        '''),
        parameters: {
          'now': at,
          'limit': limit,
          'leaseUntil': at.add(leaseDuration),
        },
      ),
    );
    return rows
        .map((row) {
          final values = row.toColumnMap();
          final event = GatewayOutboxEvent(
            eventId: values['event_id'] as String,
            eventType: values['event_type'] as String,
            aggregateType: values['aggregate_type'] as String,
            aggregateKey: _outboxJsonObject(values['aggregate_key']),
            actorId: values['actor_id'] as String,
            occurredAt: _outboxDateTime(values['occurred_at']),
            payload: _outboxJsonObject(values['payload']),
            createdAt: _outboxDateTime(values['created_at']),
          );
          return GatewayOutboxLease(
            event: event,
            attempt: (values['attempts'] as num).toInt(),
            leaseToken: values['lease_token'] as String,
            leaseUntil: _outboxDateTime(values['lease_until']),
          );
        })
        .toList(growable: false);
  }

  @override
  Future<bool> markPublished({
    required String eventId,
    required String leaseToken,
    required DateTime now,
  }) async {
    final rows = await _pool.execute(
      Sql.named('''
        UPDATE tarsius_gateway_outbox_delivery
        SET status = 'published',
            published_at = @now,
            lease_token = NULL,
            lease_until = NULL,
            last_error_code = NULL,
            updated_at = @now
        WHERE event_id = CAST(@eventId AS uuid)
          AND status = 'leased'
          AND lease_token = CAST(@leaseToken AS uuid)
          AND lease_until > @now
        RETURNING event_id
      '''),
      parameters: {
        'eventId': eventId,
        'leaseToken': leaseToken,
        'now': now.toUtc(),
      },
    );
    return rows.isNotEmpty;
  }

  @override
  Future<bool> scheduleRetry({
    required String eventId,
    required String leaseToken,
    required DateTime now,
    required DateTime availableAt,
    required String errorCode,
  }) async {
    _validateOutboxErrorCode(errorCode);
    final at = now.toUtc();
    final retryAt = availableAt.toUtc();
    if (!retryAt.isAfter(at)) throw ArgumentError.value(availableAt, 'availableAt');
    final rows = await _pool.execute(
      Sql.named('''
        UPDATE tarsius_gateway_outbox_delivery
        SET status = 'pending',
            available_at = @availableAt,
            lease_token = NULL,
            lease_until = NULL,
            last_error_code = @errorCode,
            updated_at = @now
        WHERE event_id = CAST(@eventId AS uuid)
          AND status = 'leased'
          AND lease_token = CAST(@leaseToken AS uuid)
          AND lease_until > @now
        RETURNING event_id
      '''),
      parameters: {
        'eventId': eventId,
        'leaseToken': leaseToken,
        'availableAt': retryAt,
        'errorCode': errorCode,
        'now': at,
      },
    );
    return rows.isNotEmpty;
  }

  @override
  Future<bool> markDeadLetter({
    required String eventId,
    required String leaseToken,
    required DateTime now,
    required String errorCode,
  }) async {
    _validateOutboxErrorCode(errorCode);
    final rows = await _pool.execute(
      Sql.named('''
        UPDATE tarsius_gateway_outbox_delivery
        SET status = 'dead_letter',
            dead_lettered_at = @now,
            lease_token = NULL,
            lease_until = NULL,
            last_error_code = @errorCode,
            updated_at = @now
        WHERE event_id = CAST(@eventId AS uuid)
          AND status = 'leased'
          AND lease_token = CAST(@leaseToken AS uuid)
          AND lease_until > @now
        RETURNING event_id
      '''),
      parameters: {
        'eventId': eventId,
        'leaseToken': leaseToken,
        'errorCode': errorCode,
        'now': now.toUtc(),
      },
    );
    return rows.isNotEmpty;
  }
}

Map<String, Object?> _outboxJsonObject(Object? value) {
  final decoded = value is String ? jsonDecode(value) : value;
  if (decoded is! Map) throw StateError('invalid_outbox_json_object');
  return Map<String, Object?>.from(decoded);
}

DateTime _outboxDateTime(Object? value) {
  if (value is DateTime) return value.toUtc();
  if (value is String) return DateTime.parse(value).toUtc();
  throw StateError('invalid_outbox_timestamp');
}

void _validateOutboxErrorCode(String errorCode) {
  if (errorCode.trim().isEmpty || errorCode.length > 128) {
    throw ArgumentError.value(errorCode, 'errorCode');
  }
}
library tarsius_gateway_postgres;

export 'src/postgres_gateway_store.dart';
