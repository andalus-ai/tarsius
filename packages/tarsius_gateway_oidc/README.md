# tarsius_gateway_oidc

Optional OpenID Connect discovery and local JWT access-token verification for
the framework-neutral Tarsius query gateway.

## Existing identity architecture

- `tarsius_core` owns `Principal`, `RoleAssignment`, permissions, and the
  client-side `AuthProvider` contract.
- `tarsius_auth` owns Flutter sign-in/session UI and local/remote client
  providers. It is not a server-side token verifier.
- `tarsius_gateway` owns the server-side `GatewayAuthenticator` and
  `GatewayPrincipalDirectory` contracts.
- `tarsius_gateway_oauth` supports OAuth 2.0 token introspection, including
  opaque tokens and providers that want online revocation checks.
- This package supports signed JWT access tokens with OIDC discovery and
  rotating JWKS, without creating another principal, role, or permission
  model.

## Trust and verification

1. The issuer is an explicit server configuration value and must be HTTPS.
2. Discovery is fetched from the issuer's well-known configuration endpoint.
   The returned issuer must exactly match the configured issuer.
3. The discovered JWKS URI must be HTTPS. Redirects are disabled for metadata
   and key-set requests to avoid redirect-based SSRF.
4. The JWT must be compact JWS, use an explicitly allowed asymmetric
   algorithm, contain a key ID, and must not supply remote or embedded keys.
   HMAC, `none`, unsupported algorithms, critical extensions, and private or
   symmetric JWKS keys are rejected.
5. Signature verification happens before claims are trusted. Issuer, API
   audience, subject, expiry, not-before, and issued-at time are then checked.
6. The issuer + subject pair is mapped through `GatewayPrincipalDirectory`.
   Role and assignment claims are never copied into a Tarsius principal.
7. `MonitoringQueryGateway` applies Tarsius-owned RBAC to the resolved
   principal.

The key set is cached for a configurable bounded interval (15 minutes by
default). An unknown key ID forces one metadata/JWKS refresh to support normal
key rotation. Network failures fail closed; there is no fallback to unverified
claims or an unrelated key.

## Configuration

Configure the exact issuer URL and the audience identifying the Tarsius API
resource, not merely the Flutter/OIDC client ID. Inject a server-side principal
directory that returns null for unknown or disabled subjects and loads current
Tarsius role assignments from trusted storage.

The default algorithm allowlist is RS256/384/512 and ES256/384/512. Restrict it
further when the identity provider has a narrower signing policy. Do not add
HMAC algorithms to a public-key JWKS verifier.

## Introspection versus local JWKS verification

Use `tarsius_gateway_oauth` when tokens are opaque or immediate online
revocation status is required. Use this package when the provider issues JWT
access tokens and local signature verification is desired. Local JWT
verification cannot observe revocation immediately; use short access-token
lifetimes and an explicit revocation strategy. Do not silently fall back from
JWKS verification to introspection or vice versa after an authentication
failure.

## Scope and limitations

This package validates API access tokens; it is not an OIDC browser login,
authorization-code/PKCE client, refresh-token manager, ID-token consumer,
user-provisioning service, or tenant/resource registry. It does not infer
Tarsius role grants from provider claims. Production deployments still need
server-side secret/configuration management, a trusted principal directory,
resource-grant validation, durable audit, distributed quotas, and deployment
hardening.
