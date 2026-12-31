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
query routing. Validation must never execute telemetry queries.

| Backend | Validation mechanism | Compatibility behavior |
| --- | --- | --- |
| Prometheus | `POST /api/v1/format_query` | Uses the documented formatting endpoint. A missing endpoint is `unsupported`; a parser rejection is `invalid`. |
| Loki | `POST /loki/api/v1/format_query` | Uses Loki's documented LogQL formatter, exposed by all components. Missing endpoint is `unsupported`. |
| Tempo | Injected local `TraceQLValidator` | No supported syntax-only HTTP endpoint is used. Without a local parser, result is `unsupported`. |

### Compatibility policy

Do not infer support from a product name or assumed minimum version. Backend
distributions, proxies and managed services can expose different API surfaces.
Tarsius detects support at request time:

- HTTP 404, 405 or 501 means the validation endpoint is not exposed and returns
  `unsupported`.
- HTTP 400 or 422 means the backend rejected the expression and returns
  `invalid`.
- Authorization failures, server errors, transport failures, timeouts and
  unexpected response shapes return `unavailable`.
- A successful formatting response must contain a string `data` field. That
  formatted expression is returned as `normalizedExpression`.

Prometheus' `/api/v1/parse_query` endpoint is explicitly experimental and
intended for the Prometheus web UI. Tarsius deliberately uses the documented
`/api/v1/format_query` endpoint instead, avoiding dependence on the unstable
AST response. Neither formatter evaluates the expression against telemetry
data. The endpoints' presence should still be verified against the actual
deployed service during onboarding and CI because API gateways and compatible
implementations may differ.

Validation confirms syntax acceptance only. It does not prove that referenced
metrics, labels, log streams or traces exist for a tenant.

A local TraceQL parser can be supplied without adding parser dependencies to
this package:

    final tempo = TempoProvider(
      config,
      traceQLValidator: (expression) async {
        // Invoke a local TraceQL parser; never call Tempo search APIs here.
        return localParser.validate(expression);
      },
    );

The callback returns `QueryValidationResult`; syntax errors map to
`invalid`, while parser initialization/runtime failures map to
`unavailable`. The adapter never sends validation expressions to Tempo's
`/api/search` endpoint.

## Query validation caching

Each `ProviderRegistry` owns a bounded in-memory validation cache by default.
Definitive `valid` results are cached for five minutes and `invalid` results
for thirty seconds; the cache is capped at 256 entries and uses least-recently
used eviction. Concurrent identical validations are coalesced.

`unsupported` and `unavailable` outcomes are never cached. This is
intentional: an endpoint may become available after a backend upgrade, and a
temporary outage or authorization change must not be treated as permanent.
Provider capability is therefore checked by the live adapter endpoint rather
than inferred from a cached version string. Call
`ProviderRegistry.clearValidationCache()` after changing provider configuration.
The cache is process-local, registry-local, and never persists query text.

## Request-scoped HTTP cancellation

Prometheus, Loki and Tempo expose context-aware query methods accepting
`ProviderExecutionContext`. The shared transport uses
`http.AbortableRequest` to abort only the individual upstream request. It does
not close an injected or shared HTTP client.

For gateway integrations, wrap the concrete adapter with
`GatewayPrometheusProviderAdapter`, `GatewayLokiProviderAdapter` or
`GatewayTempoProviderAdapter` from `tarsius_gateway`. This bridges the
gateway's cancellation/deadline context to the provider package without making
the provider package depend on the gateway.

Custom HTTP clients must honor abortable requests. Aborting the HTTP request
does not prove that the remote telemetry backend stopped its internal query.
