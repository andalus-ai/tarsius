import 'dart:io';

import 'package:postgres/postgres.dart';
import 'package:test/test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_gateway_postgres/tarsius_gateway_postgres.dart';

void main() {
  final databaseUrl = Platform.environment['DATABASE_URL'];
  final integrationSkip = databaseUrl == null || databaseUrl.isEmpty
      ? 'DATABASE_URL not set'
      : false;
  late Pool<void> pool;
  late PostgresGatewayStore gatewayStore;
  late PostgresGatewayOutboxStore outboxStore;
  var uniqueCounter = 0;

  setUp(() async {
    if (databaseUrl == null || databaseUrl.isEmpty) return;
    final now = DateTime.now().toUtc();
    await pool.execute(
      Sql.named('''
        UPDATE tarsius_gateway_outbox_delivery
        SET status = 'published',
            published_at = @now,
            lease_token = NULL,
            lease_until = NULL,
            updated_at = @now
        WHERE status IN ('pending', 'leased')
      '''),
      parameters: {'now': now},
    );
  });

  setUpAll(() async {
    if (databaseUrl == null || databaseUrl.isEmpty) return;
    pool = Pool<void>.withUrl(databaseUrl);
    gatewayStore = PostgresGatewayStore(pool: pool);
    outboxStore = PostgresGatewayOutboxStore(pool: pool);
  });

  tearDownAll(() async {
    if (databaseUrl != null && databaseUrl.isNotEmpty) await pool.close();
  });

  String unique(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${uniqueCounter++}';

  Future<String> createEvent() async {
    final principalId = unique('outbox-principal');
    await gatewayStore.provisionPrincipal(
      Principal(
        id: principalId,
        displayName: 'Outbox integration principal',
        assignments: const [],
      ),
      actorId: 'outbox-integration-admin',
    );
    final rows = await pool.execute(
      Sql.named('''
        SELECT event_id::text
        FROM tarsius_gateway_audit_outbox
        WHERE aggregate_key ->> 'principalId' = @principal
          AND event_type = 'principal.provisioned'
      '''),
      parameters: {'principal': principalId},
    );
    return rows.single[0] as String;
  }

  Future<String> deliveryStatus(String eventId) async {
    final rows = await pool.execute(
      Sql.named('''
        SELECT status FROM tarsius_gateway_outbox_delivery
        WHERE event_id = CAST(@eventId AS uuid)
      '''),
      parameters: {'eventId': eventId},
    );
    return rows.single[0] as String;
  }

  test('event insertion atomically creates pending delivery state', () async {
    final eventId = await createEvent();
    expect(await deliveryStatus(eventId), 'pending');
    final rows = await pool.execute(
      Sql.named('''
        SELECT attempts, lease_token, published_at, dead_lettered_at
        FROM tarsius_gateway_outbox_delivery
        WHERE event_id = CAST(@eventId AS uuid)
      '''),
      parameters: {'eventId': eventId},
    );
    expect(rows.single[0], 0);
    expect(rows.single[1], isNull);
    expect(rows.single[2], isNull);
    expect(rows.single[3], isNull);
    final lease = (await outboxStore.claimBatch(
      limit: 10,
      now: DateTime.now().toUtc().add(const Duration(seconds: 1)),
      leaseDuration: const Duration(seconds: 30),
    )).singleWhere((value) => value.event.eventId == eventId);
    expect(
      await outboxStore.markPublished(
        eventId: eventId,
        leaseToken: lease.leaseToken,
        now: DateTime.now().toUtc().add(const Duration(seconds: 2)),
      ),
      isTrue,
    );
  }, skip: integrationSkip);

  test(
    'claim and publish settlement are fenced by the current lease',
    () async {
      final eventId = await createEvent();
      final now = DateTime.now().toUtc().add(const Duration(seconds: 1));
      final leases = await outboxStore.claimBatch(
        limit: 10,
        now: now,
        leaseDuration: const Duration(seconds: 30),
      );

      final lease = leases.singleWhere(
        (value) => value.event.eventId == eventId,
      );
      expect(lease.attempt, 1);
      expect(lease.event.eventType, 'principal.provisioned');
      expect(lease.event.aggregateKey['principalId'], isNotEmpty);
      expect(
        await outboxStore.markPublished(
          eventId: eventId,
          leaseToken: lease.leaseToken,
          now: now.add(const Duration(seconds: 1)),
        ),
        isTrue,
      );
      expect(await deliveryStatus(eventId), 'published');
    },
    skip: integrationSkip,
  );

  test('concurrent workers claim disjoint batches', () async {
    final eventIds = <String>{};
    for (var i = 0; i < 6; i++) {
      eventIds.add(await createEvent());
    }
    final now = DateTime.now().toUtc().add(const Duration(seconds: 1));
    final batches = await Future.wait([
      outboxStore.claimBatch(
        limit: 3,
        now: now,
        leaseDuration: const Duration(minutes: 1),
      ),
      outboxStore.claimBatch(
        limit: 3,
        now: now,
        leaseDuration: const Duration(minutes: 1),
      ),
    ]);
    final claimed = batches.expand((batch) => batch).toList();
    final claimedIds = claimed.map((lease) => lease.event.eventId).toSet();
    expect(claimedIds.length, 6);
    expect(claimedIds, eventIds);
    for (final lease in claimed) {
      expect(
        await outboxStore.markPublished(
          eventId: lease.event.eventId,
          leaseToken: lease.leaseToken,
          now: now.add(const Duration(seconds: 1)),
        ),
        isTrue,
      );
    }
  }, skip: integrationSkip);

  test(
    'expired lease is reclaimed and stale token cannot acknowledge',
    () async {
      final eventId = await createEvent();
      final now = DateTime.now().toUtc().add(const Duration(seconds: 1));
      final first = (await outboxStore.claimBatch(
        limit: 10,
        now: now,
        leaseDuration: const Duration(seconds: 10),
      )).singleWhere((lease) => lease.event.eventId == eventId);
      final reclaimedAt = now.add(const Duration(seconds: 11));
      final second = (await outboxStore.claimBatch(
        limit: 10,
        now: reclaimedAt,
        leaseDuration: const Duration(seconds: 10),
      )).singleWhere((lease) => lease.event.eventId == eventId);

      expect(second.attempt, 2);
      expect(second.leaseToken, isNot(first.leaseToken));
      expect(
        await outboxStore.markPublished(
          eventId: eventId,
          leaseToken: first.leaseToken,
          now: reclaimedAt,
        ),
        isFalse,
      );
      expect(
        await outboxStore.markPublished(
          eventId: eventId,
          leaseToken: second.leaseToken,
          now: reclaimedAt.add(const Duration(seconds: 1)),
        ),
        isTrue,
      );
      expect(await deliveryStatus(eventId), 'published');
    },
    skip: integrationSkip,
  );

  test(
    'retry delay gates reclaim and dead-letter settlement is terminal',
    () async {
      final eventId = await createEvent();
      final now = DateTime.now().toUtc().add(const Duration(seconds: 1));
      final first = (await outboxStore.claimBatch(
        limit: 10,
        now: now,
        leaseDuration: const Duration(seconds: 30),
      )).singleWhere((lease) => lease.event.eventId == eventId);
      final availableAt = now.add(const Duration(minutes: 1));

      expect(
        await outboxStore.scheduleRetry(
          eventId: eventId,
          leaseToken: first.leaseToken,
          now: now.add(const Duration(seconds: 1)),
          availableAt: availableAt,
          errorCode: 'broker_unavailable',
        ),
        isTrue,
      );
      expect(await deliveryStatus(eventId), 'pending');
      expect(
        await outboxStore.claimBatch(
          limit: 10,
          now: availableAt.subtract(const Duration(seconds: 1)),
          leaseDuration: const Duration(seconds: 30),
        ),
        isEmpty,
      );

      final second = (await outboxStore.claimBatch(
        limit: 10,
        now: availableAt,
        leaseDuration: const Duration(seconds: 30),
      )).singleWhere((lease) => lease.event.eventId == eventId);
      expect(second.attempt, 2);
      expect(
        await outboxStore.markDeadLetter(
          eventId: eventId,
          leaseToken: second.leaseToken,
          now: availableAt.add(const Duration(seconds: 1)),
          errorCode: 'destination_rejected',
        ),
        isTrue,
      );
      expect(await deliveryStatus(eventId), 'dead_letter');
      expect(
        await outboxStore.claimBatch(
          limit: 10,
          now: availableAt.add(const Duration(days: 1)),
          leaseDuration: const Duration(seconds: 30),
        ),
        isEmpty,
      );
    },
    skip: integrationSkip,
  );

  test(
    'event facts reject updates while delivery state remains mutable',
    () async {
      final eventId = await createEvent();
      await expectLater(
        pool.execute(
          Sql.named('''
          UPDATE tarsius_gateway_audit_outbox
          SET payload = '{}'::jsonb
          WHERE event_id = CAST(@eventId AS uuid)
        '''),
          parameters: {'eventId': eventId},
        ),
        throwsA(isA<PgException>()),
      );
      final leases = await outboxStore.claimBatch(
        limit: 10,
        now: DateTime.now().toUtc().add(const Duration(seconds: 1)),
        leaseDuration: const Duration(seconds: 30),
      );
      final lease = leases.singleWhere(
        (value) => value.event.eventId == eventId,
      );
      expect(
        await outboxStore.markPublished(
          eventId: eventId,
          leaseToken: lease.leaseToken,
          now: DateTime.now().toUtc().add(const Duration(seconds: 2)),
        ),
        isTrue,
      );
      expect(await deliveryStatus(eventId), 'published');
    },
    skip: integrationSkip,
  );
}
