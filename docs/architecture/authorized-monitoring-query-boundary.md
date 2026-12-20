# Authorized Monitoring Query Boundary

Status: core client SPI implemented; embed routing, transport adapter, and server gateway remain unimplemented.

This document defines the smallest Tarsius-owned boundary between Flutter
presentation and telemetry backends. It is intentionally independent of
Alhambra, Flutter, Riverpod, and any particular HTTP framework.

## Why this boundary exists

The current client-side provider SPI is useful for local development and
trusted self-hosted deployments, but `ProviderConfig.bearerToken` and direct
Prometheus/Loki/Tempo URLs are not a production authorization boundary.
Anything shipped in a Flutter application can be inspected or extracted.
CORS does not provide authorization, and client-side RBAC cannot protect a
backend from direct requests.

Production hosts should authenticate to a Tarsius API/BFF. The BFF derives the
principal from the authenticated session, authorizes every request, resolves
provider connections and secrets on the server, applies query policy, and
returns normalized Tarsius signal models.

## Core contract

The client-facing abstraction is implemented in
`packages/tarsius_core/lib/src/monitoring_query_client.dart` and exported
from `tarsius_core.dart`:

```dart
abstract interface class MonitoringQueryClient {
  Future<MetricsResult> queryMetrics({
    required AopScope scope,
    required MetricsQuery query,
    String? providerId,
  });

  Future<LogsResult> queryLogs({
    required AopScope scope,
    required LogsQuery query,
    String? providerId,
  });

  Future<TracesResult> queryTraces({
    required AopScope scope,
    required TracesQuery query,
    String? providerId,
  });
}
```

The core package also has focused contract tests in
`packages/tarsius_core/test/monitoring_query_client_test.dart`. These verify
that typed query arguments, scope, and optional provider selection can be
passed through the interface. They do not test a network transport or enforce
authorization.

This is a transport-neutral client SPI, not a server authorization API.
Concrete HTTP clients own session attachment, refresh, serialization,
timeouts, response-size limits, and safe error decoding. The server derives
the actor from verified credentials; it must never trust a client-supplied
principal, role, organization membership, or permission list.

The existing `MetricsResult`, `LogsResult`, and `TracesResult` remain the
normalized response types. The existing provider interfaces remain the
server/local data-plane SPI. Do not make provider implementations depend on
the remote client SPI.

## Request semantics

Each request contains:

- The requested `AopScope` as resource context, not proof of access.
- The typed signal query and optional explicit provider ID.
- No backend URL, bearer token, provider secret, or client-asserted identity.

The server must:

1. Authenticate the request and resolve the principal from trusted session
   state.
2. Validate that the requested organization, application, and environment
   exist and are accessible to that principal.
3. Resolve an explicit provider ID only within the authorized scope; resolve
   a missing provider ID through a server-controlled primary-provider policy.
4. Validate query syntax, time range, step, result limit, and any provider
   selection against server policy.
5. Enforce per-principal and per-scope rate/concurrency/query-cost budgets.
6. Execute through server-side `MetricsProvider`, `LogsProvider`, or
   `TracesProvider` implementations.
7. Normalize provider output and return only permitted fields.
8. Emit a durable, redacted audit record for authorization and query outcomes.

A scope in the request is a selector. It is never an authorization claim.
Unknown and unauthorized resources should not disclose whether a resource
exists when that would create an enumeration risk.

## Failure model

The client should be able to distinguish, without exposing provider secrets:

- unauthenticated or expired session;
- forbidden scope/provider access;
- invalid or policy-rejected query;
- rate/concurrency limit;
- unavailable or timed-out upstream provider;
- malformed or oversized upstream response;
- unexpected server failure.

Provider error bodies, credentials, internal URLs, and raw stack traces must
not be forwarded to the Flutter client. The exact public exception hierarchy
and wire error codes should be designed with the first transport adapter,
rather than prematurely freezing an HTTP-specific contract in core.

## Embed integration

The standalone `tarsius_embed` package remains usable without Alhambra.
Its production configuration should evolve to accept a
`MonitoringQueryClient` (or an equivalent query-source abstraction) as an
alternative to direct local `ProviderConfig` values.

Recommended configuration modes:

- **Remote/BFF mode:** authenticated `MonitoringQueryClient`; no telemetry
  backend URLs or credentials in the Flutter app.
- **Local mode:** existing provider configs for development, demos, and
  trusted single-operator deployments.
- **Hybrid mode:** only after a deliberate routing/fallback policy exists;
  never silently fall back from a denied remote request to a less-protected
  direct backend.

The two modes should be mutually exclusive by default. Preserve the existing
local mode and avoid breaking current embedders when adding the remote mode.
The Alhambra adapter should simply pass through the host-authorized embed
configuration; it must not own authentication or authorization policy.

## Explicit non-goals

This boundary does not define:

- a complete tenant/resource registry or replace `AopScope`;
- dashboard, alert, event-ingestion, or persistence APIs;
- provider configuration CRUD or secret-management endpoints;
- an OIDC implementation or token storage mechanism;
- an HTTP framework, route naming scheme, or wire serialization format;
- cross-tenant federation or hybrid-agent synchronization.

Those require separate contracts and threat-model reviews.

## Remaining acceptance criteria

1. Implement an authenticated HTTP client in a separate package, with
   serialization tests and redacted errors.
2. Add a server-side gateway that derives identity from verified credentials
   and authorizes every scope/provider selection.
3. Add negative tests for cross-organization, cross-application,
   cross-environment, unauthorized provider IDs, expired sessions, and
   query-budget violations.
4. Adapt the embed data-loading layer to use either the remote client or the
   existing local providers, with explicit mutually exclusive configuration.
5. Verify no production Flutter build contains backend credentials.
6. Keep local/demo mode operational and run the complete package CI matrix.

Until those steps are implemented and tested, Tarsius must not claim to have a
production-secure BFF or multi-tenant query authorization boundary.
