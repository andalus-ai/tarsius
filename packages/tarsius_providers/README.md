# Tarsius Providers

Telemetry provider adapters and provider resolution for TARSIUS.

## Included adapters

- Prometheus metrics
- Grafana Loki logs
- Grafana Tempo traces
- Operational event store
- Deterministic simulated telemetry for demos and tests

## Provider query validation

Providers may optionally implement the core `QueryValidationProvider`
interface. The provider registry dispatches validation using the same explicit
provider ID or primary-provider alias used for query routing. Validation is
separate from query execution; built-in adapters report unsupported until a
reliable non-executing validator exists.

## Request-scoped HTTP cancellation

Prometheus, Loki and Tempo expose context-aware query methods accepting
`ProviderExecutionContext`. The shared transport uses `http.AbortableRequest`
to abort only the individual upstream request. It does not close an injected
or shared HTTP client.

For gateway integrations, wrap the concrete adapter with
`GatewayPrometheusProviderAdapter`, `GatewayLokiProviderAdapter` or
`GatewayTempoProviderAdapter` from `tarsius_gateway`. This bridges the
gateway's cancellation/deadline context to the provider package without making
the provider package depend on the gateway.

Custom HTTP clients must honor abortable requests. Aborting the HTTP request
does not prove that the remote telemetry backend stopped its internal query.
