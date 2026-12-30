# tarsius_gateway_postgres

Optional PostgreSQL persistence for the existing Tarsius gateway directory and
tenant resource registry. This package does not replace either service and is
not imported by `tarsius_gateway`, the Flutter console, or embedded profiles.

## Responsibilities

- Implements `GatewayDirectoryStore` and `GatewayResourceStore` using one
  host-owned PostgreSQL connection pool.
- Persists exact issuer/subject identity links, principal lifecycle and current
  role assignments.
- Persists organization → application → environment resources and exact-scope
  provider bindings with foreign keys.
- Uses transactional writes, conditional revision updates, and immutable
  audit/outbox event facts.
- Implements the transport-neutral `GatewayOutboxStore` with concurrent
  `SKIP LOCKED` claims, lease expiry/reclaim, fenced settlement, retry and
  dead-letter delivery state.
- Loads the resource hierarchy and optional provider binding with one SQL
  statement, giving the authorization decision one PostgreSQL statement
  snapshot.

## Compatibility

Requires PostgreSQL 13+ and Dart 3.9+. The adapter uses
[`package:postgres`](https://pub.dev/packages/postgres) 3.x.

## Setup

Apply the versioned migration using your deployment migration process:

```sh
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 \
  -f packages/tarsius_gateway_postgres/migrations/001_gateway_control_plane.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 \\
  -f packages/tarsius_gateway_postgres/migrations/002_gateway_outbox_delivery.sql
```

Create one pool for the application and share the adapter between the directory
and registry:

```dart
import 'package:postgres/postgres.dart';
import 'package:tarsius_gateway_directory/tarsius_gateway_directory.dart';
import 'package:tarsius_gateway_postgres/tarsius_gateway_postgres.dart';
import 'package:tarsius_gateway_registry/tarsius_gateway_registry.dart';

final pool = Pool<void>.withUrl(
  databaseUrl,
  // Configure pool size, TLS and timeouts for the deployment.
);
final store = PostgresGatewayStore(pool: pool);

final directory = PersistentGatewayPrincipalDirectory(store: store);
final registry = GatewayResourceRegistry(store: store);

// At application shutdown:
await pool.close();
```

The host owns pool lifecycle, credentials, TLS policy, migration orchestration,
backup/restore, publisher transport, dispatch scheduling, retention, and
redrive authorization. `GatewayOutboxDispatcher` and `PostgresGatewayOutboxStore`
provide the transport-neutral worker and PostgreSQL lease persistence; the host
must still provide an idempotent publisher and downstream deduplication by
immutable event ID. Do not put database URLs or credentials in source control.

Provision an existing Tarsius principal explicitly through
`store.provisionPrincipal(principal, actorId: ...)`. Identity links are never
auto-provisioned from token claims. The actor ID must be resolved by the host's
trusted administrative authorization layer.

## Transaction and concurrency behavior

- Identity uniqueness is enforced by the primary key on exact `(issuer,
  subject)`; principal foreign keys prevent orphan links.
- Principal status and assignment changes increment one authorization
  revision. A resolution reads principal, status, revision and assignments in
  one SQL statement.
- Role assignments are normalized and reference the same organization,
  application and environment hierarchy used by the registry. Invalid
  hierarchy and unknown role IDs are rejected by the service and SQL checks.
- Child creation locks its parent while checking active status and inserting.
  Provider-binding writes similarly lock the target environment.
- Resource and provider-binding updates use SQL compare-and-set conditions.
  Conflicts return `false` without writing an outbox event.
- Each successful mutation and its redacted audit/outbox record commit in the
  same transaction. The outbox event rows are immutable. Migration 002 stores mutable delivery
  state separately, and an insert trigger creates the pending delivery record
  atomically. Delivery is at-least-once; consumers must deduplicate by event ID.

A single-statement authorization snapshot is internally consistent. This does
not make a provider query and its authorization decision one distributed
transaction: revocation can still occur after the gateway's final checkpoint
or while an upstream request is in flight. Document the deployment's
revocation bound and use bounded query deadlines/cancellation.

## Tests

The package integration suite requires `DATABASE_URL` pointing to an empty
PostgreSQL 13+ database with migrations 001 and 002 applied. It exercises transactional
rollback, unique identity links, compare-and-set races, hierarchy constraints,
provider binding scope, and outbox atomicity. The GitHub Actions workflow starts
a disposable PostgreSQL 16 service for these tests.
