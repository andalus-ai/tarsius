# tarsius_gateway_registry

Storage-neutral organization/application/environment registry for the server
query gateway.

## Responsibilities

- Require an active organization before registering an application.
- Require an active application under the exact organization before registering
  an environment.
- Validate the complete organization → application → environment path on every
  gateway query, independently of RBAC role assignments.
- Read hierarchy records and the exact provider binding through one atomic
  authorization snapshot, preventing mixed-revision parent/child decisions.
- Bind provider IDs to an exact environment scope; reject unregistered or
  disabled bindings.
- Preserve lifecycle status and monotonic revisions through the host store.

## Integration

Wrap the host's normal provider resolver at the composition root:

```dart
final registry = GatewayResourceRegistry(store: resourceStore);
final resolver = RegistryScopedProviderResolver(
  registry: registry,
  delegate: hostProviderResolver,
);
final gateway = MonitoringQueryGateway(
  authenticator: authenticator,
  authorizationGuard: RegistryGatewayAuthorizationGuard(registry: registry),
  providers: resolver,
  audit: auditSink,
);
```

The resolver wrapper validates target tenant existence and provider ownership before resolving any provider. The authorization guard independently checks that matching role assignments are anchored to active resources. `RegistryGatewayAuthorizationGuard` also implements `GatewayExecutionAuthorizationGuard`: after provider resolution, the gateway rechecks the grant anchors and exact provider binding immediately before dispatching the upstream query. Use both wrappers: the resolver protects the requested target, while the guard prevents stale grants from authorizing after referenced resources are disabled or deleted. Global permissions still require a global assignment.

## Persistence contract

Implement `GatewayResourceStore` with database constraints for unique resource
keys and provider bindings, foreign keys for the parent hierarchy, transactional
status/binding updates, redacted audit/outbox writes, and consistent reads.
Implement `loadAuthorizationSnapshot` using one database snapshot/transaction;
do not compose it from independent reads outside a transaction. It must return
all available ancestors and the optional exact provider binding together.
All writes are conditional: resource creation is insert-only; status updates
compare `expectedRevision`; provider-binding writes use null for insert-only
and a concrete revision for compare-and-set updates. A stale revision returns
`false` and must not mutate data or emit a success event. Increment revisions
monotonically inside the same transaction as the mutation and outbox insert.

Soft deletion is represented by `GatewayResourceStatus.deleted`; do not reuse
deleted IDs without an explicit host policy. The service deliberately does not
choose a database. The optional `tarsius_gateway_postgres` package provides a
PostgreSQL store and versioned migration. See [Gateway Resource Store
Contract](../../docs/architecture/gateway-resource-store-contract.md) for
adapter conformance and revocation requirements.

The host must additionally ensure that disabling/deleting a parent prevents
child access within its documented revocation bound. A guard and provider
resolver may take separate snapshots; this contract does not cancel work that
was already authorized before a revocation commits.
Provider bindings are exact-scope and never inherited across tenants.

## Security boundary

A valid principal role assignment does not prove that a resource exists or that
it belongs to the requested tenant. This registry check is mandatory and
complements—not replaces—principal RBAC, token validation, audit, rate limits,
and server-side provider-secret handling.
