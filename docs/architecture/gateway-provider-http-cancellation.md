# Provider HTTP request cancellation

Status: G6.8 concrete HTTP adapter implementation.

## Supported adapters

Prometheus, Loki and Tempo now expose context-aware query methods. Their
shared HttpTelemetryProvider transport uses http.AbortableRequest and
Client.send, so cancellation aborts one request without closing the shared
client or disrupting unrelated concurrent queries.

The gateway package exports composition wrappers:

- GatewayPrometheusProviderAdapter
- GatewayLokiProviderAdapter
- GatewayTempoProviderAdapter

Wrap the concrete provider returned by your scoped resolver with the matching
adapter. The wrapper translates GatewayExecutionContext into the provider
package's transport-neutral ProviderExecutionContext; this keeps the provider
package independent of the gateway package.

## Cancellation behavior

- Caller cancellation completes the request abort trigger.
- The request deadline schedules the same per-request abort.
- Abortion before headers or while consuming the response body is mapped back
  to the gateway's cancellation/timeout result by the gateway wrapper.
- The provider never closes an injected/shared http.Client to cancel one
  query. Only providers that created their own client close it from close().
- http client implementations must support AbortableRequest for transport
  cancellation. The package's default IO and browser clients support it;
  custom clients that ignore abort triggers cannot provide this guarantee.

The gateway still cannot guarantee that Prometheus, Loki or Tempo stop backend
computation after the HTTP connection is aborted. That depends on each
backend's cancellation semantics. The test verifies client-side socket/request
abort, not server-side query-engine termination.

## Compatibility

Existing queryMetrics, queryLogs and queryTraces methods remain unchanged.
Existing injected http.Client instances remain caller-owned. Non-context
health checks and queries retain their previous behavior.
