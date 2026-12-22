# tarsius_gateway_oauth

Optional OAuth 2.0 token-introspection adapter for the framework-neutral
Tarsius query gateway.

## Why this package exists

Tarsius already owns the authentication client contract and RBAC model:

- `tarsius_core` defines `AuthProvider`, `Session`, `Principal`,
  `RoleAssignment`, and permissions.
- `tarsius_auth` provides Flutter sign-in/session UI and local/remote client
  providers.
- `tarsius_gateway` defines the server-side `GatewayAuthenticator` SPI.

This package implements that gateway SPI through an OAuth 2.0 RFC 7662
introspection endpoint. It does not add another user store, session model,
role model, or Flutter dependency.

## Trust model

1. The authorization server authenticates the gateway client and validates
   the presented access token, including its signature (when applicable),
   issuer, expiry, revocation and token status.
2. Tarsius checks `active`, the exact configured issuer, the expected API
   audience, subject and time claims in the introspection response.
3. `GatewayPrincipalDirectory` resolves the issuer + subject pair to a
   Tarsius-owned `Principal`. Role assignments are loaded from that trusted
   directory, never copied from arbitrary token role/assignment claims.
4. `MonitoringQueryGateway` applies Tarsius RBAC to the resulting principal.

The adapter performs an introspection request for each authentication attempt.
This observes revocation promptly and avoids introducing an unsafe cache.
Deployments may add a bounded cache only with an explicit revocation/TTL
policy.

## Configuration

Use the authorization server's HTTPS introspection endpoint, a confidential
gateway client, exact issuer, and an API-specific audience. Keep the client
secret in a server-side secret manager. Do not put it in Flutter configuration,
source control, telemetry, or logs.

HTTP is permitted only for loopback development endpoints. Configure endpoint
timeouts and a small response-size limit. Network/provider failures fail
closed with a safe `GatewayException`; inactive or invalid tokens return null.

## Scope and limitations

This adapter uses OAuth 2.0 token introspection, which supports opaque access
tokens and JWT access tokens when the authorization server exposes an
introspection endpoint. It does not implement OIDC discovery, browser login,
authorization-code/PKCE flows, local JWT signature verification, JWKS key
rotation, or user provisioning. Those belong in separate optional adapters
or the host identity provider. Do not treat an ID token as an API bearer
access token.

The shared gateway principal directory is responsible for mapping external identities to active
Tarsius principals and grants, including tenant/resource membership. Unknown
subjects must return null. Never fall back to a default or administrator
principal.
