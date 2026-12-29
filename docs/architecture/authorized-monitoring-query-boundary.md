# Authorized Monitoring Query Boundary

Status: core client SPI, dashboard/embed routing, Dart HTTP client adapter, framework-neutral gateway application service, optional Shelf HTTP binding, optional OAuth 2.0 introspection authenticator, and optional OIDC discovery/JWKS JWT authenticator implemented. Resource registry and PostgreSQL directory/resource persistence are implemented and verified. Provider-secret resolver, durable query-audit sink, distributed quotas, and production deployment hardening remain outstanding.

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
    required TarsiusScope scope,
    required MetricsQuery query,
    String? providerId,
  });

  Future<LogsResult> queryLogs({
    required TarsiusScope scope,
    required LogsQuery query,
    String? providerId,
  });

  Future<TracesResult> queryTraces({
    required TarsiusScope scope,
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
Concrete HTTP clients own session attachment, serialization, timeouts,
response-size limits, and safe error decoding. The host-owned token provider
owns refresh and secure session lifecycle. The gateway service consumes a deployment-supplied authenticator that must derive the actor from verified credentials; it must never trust a client-supplied principal, role, organization membership, or permission list.

The existing `MetricsResult`, `LogsResult`, and `TracesResult` remain the
normalized response types. The existing provider interfaces remain the
server/local data-plane SPI. Do not make provider implementations depend on
the remote client SPI.

## Request semantics

Each request contains:

- The requested `TarsiusScope` as resource context, not proof of access.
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

### Role-assignment hierarchy

Tarsius role assignments are scoped by the same hierarchy as a query:
organization → application → environment. A global assignment has all three
scope fields absent. An organization assignment may omit application and
environment; an application assignment must include its organization; and an
environment assignment must include both its organization and application.
Assignments that omit a required parent are malformed and do not authorize
anything, including `canAnywhere` discovery checks. This intentionally fails
closed for legacy application/environment assignments that were previously
unanchored: migrate them by supplying the owning organization rather than
relying on application IDs being globally unique. Server authorization must
always evaluate the complete `TarsiusScope`, not `canAnywhere`.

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
not be forwarded to the Flutter client. The Dart HTTP adapter exposes structured public error codes and status metadata
without returning upstream response bodies. Its route and JSON envelope are a
client contract only; no server implementation currently exists.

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

The embed now accepts a host-supplied query client. Dashboard metrics, logs and traces providers route through it when present; otherwise they retain the existing local provider path. Explicit QuerySpec provider IDs are forwarded, while implicit primary-provider selection remains null for server-side resolution. Remote failures propagate and never fall back to direct local provider URLs.

Operational-event queries remain backed by the configured local EventStore. Local provider configurations remain available for local mode and provider health/administration UI; they are not used as a fallback for remote signal queries. The Alhambra adapter can pass the query client through TarsiusEmbedConfig without owning authentication or authorization.

The current hybrid capability is remote metrics/logs/traces plus a local operational-event store. It does not implement remote/local failover or remote event querying.

## HTTP transport contract

The pure-Dart adapter lives in `packages/tarsius_http_client`. It posts to
`/api/v1/telemetry/{metrics,logs,traces}:query` using a bearer token supplied
for each request by the host. It serializes the scope and typed query, omits a
null provider ID for server-side primary-provider resolution, and decodes the
normalized signal result models. It bounds response bodies, applies request
and credential-provider timeouts, and maps failures to redacted structured
exceptions. The host owns token refresh/storage. The package's
`package:http` transport does not expose portable in-flight cancellation.

The client routes and envelopes are implemented by the optional `packages/tarsius_gateway_shelf` adapter. It maps the JSON envelope to the framework-neutral application service, bounds request bodies, validates field types and lengths, serializes normalized results, and maps failures to safe public error codes. The application service enforces trusted-principal RBAC checks, scope shape and query bounds, scoped provider resolution, per-principal in-process concurrency limits, upstream timeouts, and redacted audit records. The optional `packages/tarsius_gateway_oauth` adapter implements `GatewayAuthenticator` using OAuth 2.0 RFC 7662 token introspection. The optional `packages/tarsius_gateway_oidc` adapter performs OIDC discovery, local JWT signature verification against a bounded/cached JWKS, and unknown-`kid` refresh for key rotation. Both resolve issuer + subject through the shared `GatewayPrincipalDirectory` SPI and leave role grants Tarsius-owned; token role claims are never copied into a principal. These adapters close the basic HTTP and common token-verification integration gaps but do not by themselves make a production-secure deployable gateway.

## Principal directory contract (G5)

The shared `GatewayPrincipalDirectory` SPI maps a verified issuer + subject
pair to a Tarsius-owned principal. Production host implementations must follow
[Gateway Principal Directory Contract](gateway-principal-directory-contract.md).
In particular, they must enforce exact issuer/subject links, active-account
checks, current Tarsius-owned hierarchical role assignments, and bounded,
documented revocation propagation. Unknown, disabled, unlinked, or unavailable
directory state fails closed. Token role/group/tenant claims never become
Tarsius grants.

The SPI is intentionally storage-neutral. A durable adapter, schema/migration,
administrative link lifecycle, audit/outbox integration, and multi-instance
revocation behavior remain host responsibilities until implemented and tested.
Do not describe the SPI or this specification as a production directory.

## Explicit non-goals

This boundary does not define:

- a complete tenant/resource registry or replace `TarsiusScope`;
- dashboard, alert, event-ingestion, or persistence APIs;
- provider configuration CRUD or secret-management endpoints;
- authorization-code/PKCE browser login, refresh-token storage, user provisioning, or token storage mechanism;
- an HTTP framework, route naming scheme, or wire serialization format;
- cross-tenant federation or hybrid-agent synchronization.

Those require separate contracts and threat-model reviews.

## Remaining acceptance criteria

1. Add integration tests against a real HTTP server and the existing HTTP client, including request/response compatibility and transport disconnect behavior.
2. Implement a scoped provider resolver backed by server-side secret storage, resource-grant validation, and durable audit sink; define a revocation strategy for locally verified JWT access tokens.
3. Replace process-local concurrency limiting with distributed per-principal, per-scope rate and query-cost budgets.
4. Add negative tests for cross-organization, cross-application, cross-environment, unauthorized provider IDs, expired/revoked sessions, malformed payloads, and distributed quota violations.
5. Extend remote query support to operational events and define durable event ingestion separately.
6. Verify no production Flutter build contains backend credentials.
7. Keep local/demo mode operational and run the complete package CI matrix.

Until those steps are implemented and tested, Tarsius must not claim to have a
production-secure BFF or multi-tenant query authorization boundary.
