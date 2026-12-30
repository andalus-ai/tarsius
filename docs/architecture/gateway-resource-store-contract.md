# Gateway Resource Store Contract

Status: G6.4–G6.5 contract with a verified optional PostgreSQL adapter in
`packages/tarsius_gateway_postgres`. PostgreSQL 16 CI passes both migrations,
formatting, analysis, and directory/resource/outbox integration tests. The
adapter does not itself provide a measured multi-replica revocation bound.

## Ownership

The optional `tarsius_gateway_postgres` package provides a PostgreSQL
implementation. The host application owns database provisioning, migration
execution, pool lifecycle, credentials/TLS, backups, outbox delivery and
operational monitoring. Alternate database implementations remain host-owned.
Keep database dependencies outside `tarsius_gateway_registry` so the service
remains storage-neutral.

## Canonical keys and hierarchy

- Resource identity is the exact tuple
  `organizationId + applicationId? + environmentId?`.
- Provider binding identity is the exact resource tuple plus `providerId`.
- IDs are opaque and case-sensitive; do not normalize them.
- Enforce unique constraints on both canonical keys.
- Enforce parent foreign keys: application → organization and environment →
  application (which itself belongs to the organization).
- Child creation must verify the parent is active in the same transaction as
  the insert; a service-level parent read followed by an insert is not enough
  to prevent a concurrent parent disable/delete.
- A deleted resource key is terminal and cannot be silently re-created.
- A provider binding is valid only for one exact environment; never inherit it
  across organizations, applications, or environments.

## Conditional mutation semantics

Every write must be atomic and use the following compare-and-set rules:

| SPI operation | Required storage behavior |
| --- | --- |
| `putResource(record)` | Insert only. Return false if the canonical key already exists. |
| `setResourceStatus(key, status, expectedRevision)` | Update only if the current revision equals `expectedRevision`; otherwise return false and leave the row unchanged. |
| `putProviderBinding(binding, expectedRevision: null)` | Insert only; return false if the binding key exists. |
| `putProviderBinding(binding, expectedRevision: n)` | Update only if the current revision equals `n`; otherwise return false and leave the row unchanged. |

A successful mutation increments the stored revision monotonically. The
revision check, data change, and outbox insert must happen in one transaction.
A conflict must not create an audit/outbox event that claims the mutation
succeeded. The service maps a conditional-update conflict to
`GatewayRegistryException('revision_conflict')`.

Do not implement compare-and-set as a read followed by an unconditional write.
Use a conditional SQL update/insert, transaction isolation with row locking, or
the equivalent atomic primitive in the selected store.

## Audit and outbox

For every successful administrative mutation, persist a redacted audit event
and an outbox event in the same transaction as the resource/binding change.
At minimum include:

- a stable event ID and event type;
- canonical resource key and resulting revision;
- mutation kind and resulting lifecycle/binding state;
- actor ID and server-generated timestamp;
- correlation/request ID when supplied by the host.

Do not include bearer tokens, provider credentials, raw telemetry, or secret
configuration. Outbox consumers must be idempotent by event ID and tolerate
at-least-once delivery. Failed or conflicted writes must not publish success
events. The host defines retention, encryption, access controls, retries, and
dead-letter handling.

## Read consistency and revocation

Authorization reads must observe committed state and must not use an
unbounded process-local cache. A multi-replica host must document its maximum
revocation propagation delay and test it across gateway instances. If the
deployment promises immediate revocation, every authorization decision must
read from an authoritative source with the required consistency; asynchronous
outbox delivery alone is not an immediate-revocation guarantee.

The authorization SPI exposes `loadAuthorizationSnapshot(key, providerId?)`.
Each call must return the organization, requested application/environment,
and optional exact provider binding from one consistent committed database
snapshot. Do not implement it by calling `findResource` repeatedly outside a
transaction. A repeatable-read transaction, database snapshot, or equivalent
atomic read primitive is required. Missing ancestors remain explicit nulls;
the registry fails closed.

This makes each individual grant-anchor or target-scope validation internally
consistent. G6.6 adds a final execution checkpoint: after provider resolution,
the gateway revalidates the grant anchors and exact provider binding immediately
before dispatching the upstream query. The checkpoint uses fresh authoritative
reads and fails closed on denial, timeout, or store failure. It narrows the
revocation race window but is not a lease, transaction spanning the provider
call, or cancellation mechanism. A revocation can still commit after the
checkpoint or while an upstream request is running; already-dispatched work is
not cancelled. Deployments must document that boundary and use provider-side
cancellation/short deadlines if they require stronger in-flight guarantees.

## Required adapter conformance tests

A concrete adapter must prove:

1. Two concurrent creates for the same resource key yield exactly one success.
2. Two updates from the same expected revision yield exactly one success.
3. A stale resource or provider-binding revision leaves stored state unchanged.
4. Successful revisions increase monotonically and are never reused.
5. Child creation racing with parent disable/delete cannot create an active
   orphan beneath an inactive parent.
6. The resource mutation and audit/outbox row commit or roll back together.
7. Duplicate outbox delivery is harmless to consumers.
8. Parent foreign keys and exact tenant/provider binding constraints hold.
9. Deleted resource IDs cannot be reactivated or silently reused.
10. One authorization snapshot never mixes parent/child revisions from
    different committed states.
11. A provider binding in a snapshot belongs to the exact requested key and ID.
12. A committed disable/delete is visible to every gateway replica within the
    documented revocation bound.
13. Store failure never turns an authorization lookup into an allow decision.

## Delivery boundary

G6.4 and G6.5 are implemented and verified by the optional
`tarsius_gateway_postgres` package: migration 001 defines the relational
hierarchy, identity, grant, provider-binding and immutable audit/outbox event
tables; migration 002 adds separate leased delivery state. The adapter
implements transactional mutations, compare-and-set writes, one-statement
authorization snapshots, `SKIP LOCKED` batch claims, lease fencing, retry and
dead-letter transitions. PostgreSQL 16 CI passes migration, formatting,
analysis, and integration tests. The host still owns migration orchestration,
connection lifecycle, publisher transport, scheduling, retention, backups,
and its measured cross-replica revocation guarantee.
