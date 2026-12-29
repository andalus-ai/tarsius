# Tarsius Providers

Telemetry provider adapters and provider resolution for TARSIUS.

## Included adapters

- Prometheus metrics
- Grafana Loki logs
- Grafana Tempo traces
- Operational event store
- Deterministic simulated telemetry for demos and tests

## Provider query validation

The core `QueryValidationProvider` capability is optional and is dispatched by
the registry using the same explicit provider ID or primary-provider alias as
query routing. Validation must not execute telemetry queries.

- **Prometheus:** calls the non-executing `/api/v1/parse_query` endpoint. The
  Prometheus documentation marks this endpoint experimental and intended for
  its own UI, so availability and response shape may vary by server version.
  Servers that do not expose it report `unsupported`; parser rejections report
  `invalid`; authorization and transient failures report `unavailable`.
- **Loki:** calls `/loki/api/v1/format_query` to parse and normalize LogQL without
  running a log query. Older servers without this endpoint report
  `unsupported`.
- **Tempo:** remains `unsupported` until a supported non-executing TraceQL
  parser/validation endpoint is available. The adapter deliberately does not
  run a trace search to infer syntax validity.

Validation calls have a bounded timeout and diagnostics intentionally omit
backend response bodies, request URLs and credentials. A successful parser
response confirms syntax acceptance only; it does not prove that referenced
metrics, labels, streams or traces exist in a tenant.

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
