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

switch (result.status) {
  case QueryValidationStatus.valid:
    // The provider accepted the expression.
    break;
  case QueryValidationStatus.invalid:
    // Provider diagnostics explain the syntax/semantic problem.
    break;
  case QueryValidationStatus.unsupported:
    // No validator is implemented by this adapter.
    break;
  case QueryValidationStatus.unavailable:
    // A validator exists but could not complete its check.
    break;
}
```

Validation is deliberately separate from telemetry query execution. The
registry does not run a query as a syntax check, and it does not infer validity
from provider connectivity or capability support. An adapter without the
optional interface returns `unsupported`; transient validation failures
should return `unavailable`. Neither state should be treated as an invalid
expression.

The built-in Prometheus, Loki and Tempo adapters currently expose query
execution but do not claim to parse PromQL, LogQL or TraceQL. They therefore
remain `unsupported` until a reliable, non-executing validation mechanism is
implemented. This avoids treating a successful data query as a syntax check or
introducing incomplete hand-written parsers.

Validation requests intentionally contain only signal kind and expression.
Provider credentials and tenant authorization context are not copied into the
request or diagnostics. Remote adapters must use their configured credentials
securely and avoid returning secrets in diagnostic messages.

## Development

Run package tests from this directory:

```sh
dart test
```
