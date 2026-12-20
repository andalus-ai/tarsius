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

The optional `tarsius_gateway_shelf` package provides a Shelf HTTP binding for the versioned routes used by `tarsius_http_client`. It handles bounded JSON parsing, bearer-header extraction, normalized response serialization, and safe status mapping while keeping Shelf out of this package's dependencies. See `../tarsius_gateway_shelf/README.md` for mounting guidance.

This is an application service, not a complete HTTP server. It intentionally
does not implement OIDC/JWT verification, durable audit storage, distributed
rate limiting, provider-secret storage, organization/resource existence
validation, or an HTTP framework binding. Those must be supplied by the
deployment composition root before production use.

## Integration sequence

1. Implement `GatewayAuthenticator` with the deployment's trusted identity
   provider.
2. Implement `ScopedProviderResolver` against server-side provider metadata
   and secret storage.
3. Implement a durable `GatewayAuditSink`.
4. Bind the service to the HTTP routes specified in
   `tarsius_http_client/README.md`.
5. Add deployment-wide distributed quotas and tenant/resource grant checks.
