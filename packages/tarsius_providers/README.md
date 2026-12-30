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
Providers may optionally implement the core `QueryValidationProvider`
interface. The provider registry dispatches validation using the same explicit
provider ID or primary-provider alias used for query routing.

Validation is separate from telemetry query execution:

- Prometheus uses `POST /api/v1/parse_query` to parse PromQL into an AST.
  Prometheus documents this endpoint as experimental and intended for its own
  UI; availability and response compatibility depend on the deployed backend.
- Loki uses `POST /loki/api/v1/format_query`. Loki documents that invalid
  LogQL is rejected and valid expressions are formatted, without executing a
  log query.
- Tempo accepts an optional injected `TraceQLValidator`, which must be a local,
  syntax-only parser. Without one, validation remains `unsupported`. The
  adapter never sends a validation expression to Tempo's `/api/search`
  endpoint.

The shared HTTP adapter maps parser rejection (HTTP 400/422) to `invalid`,
missing endpoints (HTTP 404/405) to `unsupported`, and transport/server or
unexpected response failures to `unavailable`. Successful parser responses
are `valid`; Loki's formatted expression is returned as
`normalizedExpression`. Backend response bodies are not copied into
diagnostics.

Validation checks syntax only. It does not prove that referenced metrics,
labels, log streams or tenant data exist. A TraceQL parser can be supplied by
an integration package without adding a parser dependency to the provider
package:

    final tempo = TempoProvider(
      config,
      traceQLValidator: (expression) async {
        // Invoke a local TraceQL parser here; do not call Tempo search APIs.
        return localParser.validate(expression);
      },
    );

The callback returns `QueryValidationResult`; parser syntax errors should map
to `invalid`, while parser initialization/runtime failures should map to
`unavailable`. Keep parser-specific dependencies outside this package so the
Tempo adapter remains lightweight and version-neutral. Prometheus-compatible services may
not expose the experimental parser endpoint; this is reported as
`unsupported`, not as a syntax error.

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
