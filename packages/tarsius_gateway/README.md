# tarsius_gateway

Framework-neutral server-side application service for authorized Tarsius
metrics, logs and traces queries.

## Security boundaries

- `GatewayAuthenticator` must validate the bearer token with the trusted
  identity provider (issuer, audience, signature, expiry and revocation).
- The returned `Principal` and role assignments must come from trusted
  server-side identity/authorization data. Never construct them from request
  JSON.
- `ScopedProviderResolver` must resolve a provider only inside the requested
  authorized scope and load credentials from server-side secret storage.
- `GatewayAuditSink` must persist redacted query outcomes.
- The HTTP framework adapter must accept only the Authorization header for
  identity, parse bounded JSON, map `GatewayException` to safe JSON, and never
  echo upstream errors or secrets.

## Current implementation

The package enforces the existing Tarsius RBAC permissions for metrics, logs
and traces; validates scope shape, time ranges, query sizes, limits and metric
step; applies per-principal in-process concurrency limits and upstream
timeouts; and emits audit records on authorized query execution attempts.

### Provider cancellation and deadlines

Each query may receive an optional `Stream<void>` cancellation signal from
its host. The gateway creates a `GatewayExecutionContext` with a deadline,
remaining-time accessor, cancellation stream, and `throwIfCancelled()` helper.
Providers can opt into cooperative cancellation by implementing
`CancellableMetricsProvider`, `CancellableLogsProvider`, or
`CancellableTracesProvider` and honoring both the cancellation signal and
the deadline. The gateway signals cancellation when the caller cancels or the
request timeout expires, and stops waiting for the provider result.

Existing providers remain compatible and continue through their original
query methods. See the [provider execution context contract](../../docs/architecture/gateway-provider-execution-context.md) for adapter requirements and guarantees. They cannot be forcibly stopped by this SPI: cancellation only
reaches providers that implement the optional capability. HTTP framework
adapters may bridge a disconnect signal when the framework exposes one; this
package does not assume that Shelf can observe a disconnect after the request
body has been consumed. Hosts must not claim upstream cancellation for legacy
providers.

The optional `tarsius_gateway_shelf` package provides a Shelf HTTP binding for the versioned routes used by `tarsius_http_client`. It handles bounded JSON parsing, bearer-header extraction, normalized response serialization, and safe status mapping while keeping Shelf out of this package's dependencies. See `../tarsius_gateway_shelf/README.md` for mounting guidance.

This is an application service, not a complete HTTP server. Optional adapters
are kept outside this package: `tarsius_gateway_shelf` supplies the Shelf HTTP
binding, `tarsius_gateway_oauth` supplies OAuth 2.0 RFC 7662 token
introspection, and `tarsius_gateway_oidc` supplies OIDC discovery plus local
JWT/JWKS access-token verification. Both map verified issuer + subject through the shared
`GatewayPrincipalDirectory` SPI. The introspection adapter delegates
cryptographic token validation and revocation to the authorization server;
the JWKS adapter verifies signatures locally and cannot observe revocation
immediately.

Durable audit storage, distributed rate limiting, provider-secret storage,
organization/resource existence validation, and production deployment
hardening must still be supplied by the composition root. When resource-aware
authorization is enabled, pass a GatewayAuthorizationGuard to validate live
resource anchors on role assignments; a guard timeout or store failure is
mapped to a safe authorization-unavailable response and never falls back to
RBAC-only authorization. The host-owned
principal directory must also satisfy the [G5 principal directory contract](../../docs/architecture/gateway-principal-directory-contract.md),
including exact issuer/subject linking, active-account checks, current
hierarchical grants, and documented revocation propagation. The SPI and
contract do not constitute a durable production adapter.

### Concrete provider cancellation adapters

The Prometheus, Loki and Tempo HTTP providers support per-request aborts when
wrapped with `GatewayPrometheusProviderAdapter`, `GatewayLokiProviderAdapter`,
or `GatewayTempoProviderAdapter` from the gateway package. Use these wrappers
in `ScopedProviderResolver` to carry the gateway deadline and cancellation
signal through to `http.AbortableRequest`. The provider package does not depend
on the gateway package. See the [HTTP cancellation contract](../../docs/architecture/gateway-provider-http-cancellation.md)
for transport requirements and limitations.

## Integration sequence

1. Choose `OAuth2IntrospectionAuthenticator` for opaque tokens or online
   revocation checks, or `OidcJwksAuthenticator` for signed JWT access tokens.
   Both require a server-owned `GatewayPrincipalDirectory`.
2. Implement `ScopedProviderResolver` against server-side provider metadata
   and secret storage.
3. Implement a durable `GatewayAuditSink`.
4. Bind the service to the HTTP routes specified in
   `tarsius_http_client/README.md`.
5. Add deployment-wide distributed quotas and tenant/resource grant checks.
