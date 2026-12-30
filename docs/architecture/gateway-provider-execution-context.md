# Gateway Provider Execution Context and Cancellation

Status: G6.7 provider-side cooperative cancellation contract.

## Request lifecycle

The gateway creates one `GatewayExecutionContext` for each query. It carries:

- an absolute deadline derived from the gateway clock and request timeout;
- a `remaining` duration for adapters to bound network and backend operations;
- a broadcast cancellation stream and `whenCancelled` future;
- `isCancelled` and `throwIfCancelled()` for cooperative checks.

A host may pass a cancellation stream to `queryMetrics`, `queryLogs`,
or `queryTraces`. When that stream emits, the gateway signals the
execution context and stops waiting for the query. When the gateway deadline
expires, it signals the same cancellation context before returning
`upstream_timeout`.

## Provider opt-in

Existing provider interfaces remain unchanged. A provider opts in per signal
by implementing one of:

- `CancellableMetricsProvider`
- `CancellableLogsProvider`
- `CancellableTracesProvider`

The gateway dispatches to the context-aware method only when the resolved
provider implements the matching interface. Otherwise it invokes the legacy
method, preserving compatibility.

Opted-in providers must:

1. Check cancellation before starting expensive work and between meaningful
   stages or batches.
2. Bound outbound calls and backend operations by `context.remaining`.
3. Subscribe to `context.cancellation` or await `context.whenCancelled`
   while work is pending, and abort/close cancellable client operations.
4. Release response bodies, sockets, cursors, and other resources on cancellation.
5. Avoid returning partial data as a successful complete result unless the
   provider contract explicitly supports partial results.

## Guarantees and limitations

The gateway stops awaiting a cancelled/timed-out query and notifies opted-in
providers. Dart `Future` cancellation is cooperative: the gateway cannot
forcibly terminate arbitrary futures, threads, remote queries, or legacy
provider methods. A provider that ignores the context may continue consuming
resources after the gateway has returned. Hosts must not claim cancellation
unless the concrete adapter implements and tests the capability.

A host HTTP adapter may supply a disconnect signal only when its server
framework exposes a reliable request-abort event. The gateway does not infer
disconnect from an ordinary request-body stream completing. The Shelf adapter
currently does not wire a disconnect signal; caller cancellation is available
to direct gateway integrations and future adapters with a supported abort API.

This is independent of G6.6's final authorization checkpoint. The checkpoint
still runs before dispatch; the execution context governs work after dispatch.
Neither mechanism alone guarantees cancellation of remote work that has
already escaped the provider adapter.

## Required conformance tests

- Caller cancellation reaches opted-in metrics, logs, and traces providers.
- Deadline expiry emits cancellation and returns a gateway timeout.
- Cancellation before provider dispatch prevents the provider query from starting.
- Legacy providers remain source-compatible and their non-cooperative behavior
  is documented.
- Provider adapters close resources and stop remote work when their underlying
  client supports cancellation.


## Cancellation lifecycle observations (G6.11)

`GatewayExecutionObserver` is an optional, framework-neutral telemetry SPI.
It receives one `GatewayExecutionObservation` when an execution finishes, with
outcome, a safe reason code, elapsed duration, and an optional typed
`GatewayCancellationReason` (`caller`, `clientDisconnected`, `administrative`,
or `deadlineExceeded`). Hosts identify the source of an external cancellation
when passing the cancellation stream; deadline expiry is assigned by the
gateway.

Observations intentionally omit principal identifiers, tenant/resource scope,
provider identifiers, query expressions, credentials, telemetry contents and
raw exception messages. The observer is not an audit store. Observer failures
are isolated so telemetry cannot alter the query result; durable audit remains
the responsibility of `GatewayAuditSink`.

Elapsed duration measures the gateway's observed request lifecycle, not proof
that a remote provider or backend has stopped. Cancellation remains
cooperative, and already-dispatched remote work may outlive the gateway call.
