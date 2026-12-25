# tarsius_providers

Concrete telemetry adapters for Prometheus, Grafana Loki and Grafana Tempo,
plus simulated and operational-event providers.

## HTTP lifecycle

The Prometheus, Loki and Tempo adapters share HttpTelemetryProvider.
Legacy query methods remain available. Context-aware methods accept a
ProviderExecutionContext with an absolute deadline and cancellation stream.
They use http.AbortableRequest so one cancelled query does not close the
shared HTTP client or interrupt other requests.

For gateway integrations, wrap concrete adapters with the matching
GatewayPrometheusProviderAdapter, GatewayLokiProviderAdapter or
GatewayTempoProviderAdapter from tarsius_gateway. The wrappers bridge
the gateway's per-query context to the provider transport context.

Cancellation depends on the injected http.Client implementation honoring
abortable requests. The default IO and browser clients support this API.
Custom clients must preserve abort semantics. Aborting the HTTP request does
not prove that the remote telemetry backend has stopped its internal query.

## Ownership

A provider-created HTTP client is closed by provider.close(). An injected
client remains owned by its caller and is never closed to cancel an individual
request.
