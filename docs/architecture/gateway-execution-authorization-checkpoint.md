# Gateway Execution Authorization Checkpoint

Status: G6.6 execution-boundary contract. This is a storage-neutral revalidation
checkpoint, not a distributed lease or in-flight cancellation protocol.

## Request sequence

For deployments that configure a live authorization guard, the gateway:

1. Applies local RBAC and the initial live authorization guard.
2. Resolves the scoped provider through the host resolver (the registry wrapper
   validates the exact tenant path and provider binding).
3. Calls `GatewayExecutionAuthorizationGuard.isAuthorizedForExecution` when
   implemented by the configured guard. The registry implementation rechecks
   active grant anchors and the exact target/provider binding using fresh
   authorization snapshots.
4. Dispatches the provider query only when the checkpoint returns `true`.

A legacy guard that does not implement the optional checkpoint interface is
re-invoked through `isAuthorized` at the same final boundary. A missing guard
preserves the existing local-RBAC-only deployment behavior; production hosts
requiring live revocation must configure both registry wrappers.

## Failure behavior

A denied checkpoint returns forbidden. A checkpoint timeout or backing-store
failure returns authorization unavailable and must not dispatch the provider
query. The checkpoint is bounded by the gateway request timeout.

## Consistency and limits

The registry implementation reads grant anchors and target/provider binding
through separate consistent snapshots. Each snapshot is internally consistent,
but they are not one cross-resource transaction. Revocation can still commit
after the final checkpoint or while the upstream request is running. This
milestone does not cancel an already-dispatched provider call, issue a reusable
lease, or guarantee immediate cross-replica revocation.

Hosts must use authoritative reads with a documented revocation bound. If
in-flight cancellation is required, a future provider SPI must carry a
cancellation/deadline context through the adapter and define behavior for
providers that cannot stop work. Do not describe this checkpoint as a lease or
as an immediate-revocation guarantee.

## Required tests

- Verify the sequence is initial authorization → provider resolution → final
  checkpoint → provider dispatch.
- Denial at the final checkpoint prevents the provider query.
- Checkpoint timeout and store failure prevent dispatch and fail closed.
- The registry checkpoint rejects disabled grant anchors and disabled/missing
  exact provider bindings.
- Verify metrics, logs, and traces all pass through the same boundary.
