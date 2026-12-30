# Gateway Outbox Delivery

Status: transport-neutral dispatcher contracts and an optional PostgreSQL
lease store are implemented. Delivery remains at-least-once and requires a
host-supplied publisher, scheduler, and operational monitoring.

## Ownership boundaries

- `tarsius_gateway` writes redacted audit/outbox event facts in the same
  transaction as successful directory and resource mutations.
- `tarsius_gateway_outbox` owns the storage-neutral event, lease, store,
  publisher, retry, and bounded dispatch contracts.
- `tarsius_gateway_postgres` owns PostgreSQL delivery-state persistence and
  concurrent lease claiming. PostgreSQL is optional and stays outside gateway
  core and Flutter packages.
- The host owns broker/webhook transports, credentials, dispatch cadence,
  process lifecycle, metrics export, retention policy, and alerting.

## Event and delivery separation

Outbox event facts are immutable after insertion. Migration 002 moves mutable
delivery metadata out of `tarsius_gateway_audit_outbox` into
`tarsius_gateway_outbox_delivery`. An insert trigger creates a pending delivery
row in the same transaction as the event insert. The event row contains the
event ID, type, aggregate identity, actor, occurrence time, payload, and
creation time. Delivery state contains attempts, availability time, lease
token/deadline, published/dead-letter timestamps, and a bounded error code.

The migration preserves any earlier `published_at` state while backfilling the
delivery table and drops the legacy pending index. The old nullable event-table
column is retained but never used; the delivery table is the sole source of
delivery status. Event updates are rejected by a database trigger. Retention
deletion is a separate host maintenance responsibility and cascades to the
corresponding delivery row.

## Claim and settlement protocol

`PostgresGatewayOutboxStore.claimBatch` uses one transaction and
`FOR UPDATE SKIP LOCKED` to claim a bounded batch without making concurrent
workers wait on the same event. A claim increments the attempt count, issues
a fresh UUID lease token, and sets the lease deadline. Expired leases become
eligible for a new claim.

Every settlement is fenced by event ID, lease token, leased status, and an
unexpired lease deadline:

- `markPublished` marks delivery complete and clears the lease.
- `scheduleRetry` returns the event to pending at a future `available_at`.
- `markDeadLetter` moves a terminal failure to dead letter.
- A stale or expired lease returns `false`; it cannot overwrite a newer
  worker's state.

The dispatcher uses a bounded batch, bounded parallelism, per-publish absolute
deadlines, capped exponential backoff, configurable maximum attempts, and safe
error codes. It calculates the number of publish waves as
`ceil(batchSize / parallelism)` and rejects configurations whose lease does not
cover all worst-case publish timeouts plus a safety margin. Publishers must
honor the supplied deadline and cancel their underlying network operation;
`Future.timeout` alone cannot cancel an in-flight transport. Unexpected
publisher exceptions are reduced to `publish_failed`; raw exception text is
never persisted.

## Delivery semantics and operations

This is **at-least-once**, not exactly-once. A publisher may deliver an event
and then lose its lease before the acknowledgement commits. The event can be
delivered again. Every publisher and downstream consumer must deduplicate by
the immutable event ID.

Set the lease duration to cover every bounded publish wave plus operational
slack. If a process crashes, the lease expires and another worker can reclaim
the event.

The dispatcher deliberately has no timer or background isolate. The host
schedules `dispatchOnce()`, controls shutdown, and exports metrics such as
pending backlog, oldest pending age, publish latency, retry count, lease loss,
and dead-letter count. Alert on sustained backlog and dead-letter growth.

Dead-letter records remain available for operator inspection and controlled
redrive. Redrive must preserve the original event ID or record an explicit
redrive relationship; it must not mutate the immutable event payload. Retention
and redrive authorization are host responsibilities.

## Verification

The PostgreSQL integration suite verifies atomic delivery-row creation,
concurrent disjoint claims, lease expiry/reclaim, stale-token rejection, retry
availability, dead-letter terminal state, and event immutability. CI applies
migrations 001 and 002 to PostgreSQL 16 before formatting, analysis, and
integration tests.
