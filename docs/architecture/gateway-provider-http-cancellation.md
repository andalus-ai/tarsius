# Provider HTTP request cancellation

Status: implemented as an opt-in provider transport capability.

## Supported adapters

Prometheus, Loki and Tempo expose context-aware query methods. Their shared
`HttpTelemetryProvider` transport uses `http.AbortableRequest` and
`Client.send`, so cancellation aborts one request without closing the shared
client or disrupting unrelated concurrent queries.

The gateway package exports composition wrappers:

- `GatewayPrometheusProviderAdapter`
- `GatewayLokiProviderAdapter`
- `GatewayTempoProviderAdapter`

Wrap the concrete provider returned by your scoped resolver with the matching
adapter. The wrapper translates `GatewayExecutionContext` into the provider
package's transport-neutral `ProviderExecutionContext`; this keeps the
provider package independent of the gateway package.

## Cancellation behavior

- Caller cancellation completes the per-request abort trigger.
- The request deadline schedules the same per-request abort.
- Abortion before headers or while consuming the response body is mapped back
  to the provider cancellation exception and then to the gateway cancellation
  or timeout result.
- The provider never closes an injected/shared `http.Client` to cancel one
  query. Only providers that created their own client close it from `close()`.
- HTTP client implementations must support `AbortableRequest`; custom
  clients that ignore abort triggers cannot provide this guarantee.

Aborting the HTTP request does not prove that Prometheus, Loki or Tempo stop
backend computation. That depends on each backend's cancellation semantics.
The integration test verifies client-side request abort, not server-side
query-engine termination.

## Compatibility

Existing `queryMetrics`, `queryLogs` and `queryTraces` methods remain
unchanged. Existing injected HTTP clients remain caller-owned. Health checks
and legacy query methods retain their previous behavior.
