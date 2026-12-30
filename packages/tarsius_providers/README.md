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
provider ID or primary-provider alias used for query routing:

```dart
final result = await registry.validateQuery(
  '@metrics',
  const QueryValidationRequest(
    kind: SignalKind.metrics,
    expression: 'up',
  ),
);
```

Validation is deliberately separate from telemetry query execution:

- Prometheus uses `POST /api/v1/parse_query` to parse PromQL into an AST.
  This endpoint is documented by Prometheus as experimental and intended for
  its own UI; availability and response compatibility therefore depend on the
  deployed Prometheus-compatible backend.
- Loki uses `POST /loki/api/v1/format_query`. Loki documents this endpoint as
  returning an error for invalid LogQL and otherwise returning a formatted
  expression. It parses/formats the expression without running a log query.
- Tempo remains `unsupported`: the current adapter has no documented,
  non-executing TraceQL parser endpoint to call.

The shared HTTP adapter maps parser rejection (HTTP 400/422) to `invalid`,
missing endpoints (HTTP 404/405) to `unsupported`, and transport/server or
unexpected response failures to `unavailable`. Successful parser responses
are `valid`; Loki's formatted expression is returned as
`normalizedExpression`. Backend response bodies are not copied into
diagnostics, and validation diagnostics do not include credentials.

The Prometheus parser endpoint is experimental. Deployments should treat
`unsupported` as an explicit compatibility limitation rather than assuming
that every Prometheus-compatible service implements it. Validation does not
prove that referenced metrics, labels, log streams, or tenant data exist.

## Development

Run package tests from this directory:

```sh
dart test
```
