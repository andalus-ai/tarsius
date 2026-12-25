# Gateway Principal Directory Contract

Status: contract specification for G5. The repository currently defines the
framework-neutral `GatewayPrincipalDirectory.resolve(issuer, subject)` SPI;
this document specifies the production conformance requirements for host
implementations. It does not claim that a durable directory adapter exists.

## Responsibility and trust boundary

The directory is the authoritative mapping between a cryptographically
verified external identity and a Tarsius-owned principal with current
authorization assignments. It is not an identity-provider client and must not
parse or trust access-token role, group, organization, tenant, or permission
claims.

The authenticator must verify the token first (issuer, audience, signature or
introspection status, expiry and applicable token-use constraints). Only then
may it pass the verified issuer and subject to the directory.

## Identity-link semantics

A directory implementation must:

- Match the exact verified `issuer + subject` pair. Do not lowercase,
  trim, URL-normalize, or otherwise rewrite either value unless the identity
  provider's documented identifier contract explicitly requires it.
- Enforce a unique identity link for each issuer/subject pair. A subject from
  one issuer is never interchangeable with the same subject from another.
- Resolve only explicitly linked identities. Do not auto-provision a user
  from an arbitrary valid token unless a separate, audited provisioning policy
  explicitly enables that behavior.
- Return no principal for an unknown, unlinked, disabled, deleted, suspended,
  or otherwise ineligible account.
- Return a stable Tarsius principal ID; external subject identifiers are not
  Tarsius principal IDs.
- Support unlinking and relinking without silently transferring the old
  principal's role assignments to a different person.

Issuer/subject linking, unlinking, account disablement, and relinking are
administrative security operations. They require authorization, audit
metadata, and concurrency-safe uniqueness enforcement.

## Authorization snapshot

Every successful resolution must load the principal's current Tarsius-owned
role assignments and status from trusted server-side storage. The returned
snapshot must be complete enough for `PolicyAccessChecker` to evaluate the
full requested `TarsiusScope`.

Role assignments must preserve the organization → application → environment
hierarchy. An application grant must carry its owning organization; an
environment grant must carry both its organization and application. Malformed
assignments fail closed and must not become global or cross-tenant grants.

The directory must not:

- derive permissions or built-in role IDs from token claims;
- infer organization membership from email domain, display name, or an
  unverified profile attribute;
- treat a client-supplied scope as evidence of membership;
- widen a scoped assignment because an application or environment identifier
  happens to be globally unique;
- return stale assignments after a disablement or grant revocation.

## Revocation and consistency

A successful lookup is an authorization decision input, not a long-lived
session entitlement. Production implementations must document and enforce
the following behavior:

1. Account disablement, identity unlinking, membership removal, and role
   revocation take effect on the next authorization lookup.
2. If lookup results are cached, the cache must have a documented short
   maximum lifetime and a reliable invalidation/version mechanism for security
   mutations. An unbounded or process-lifetime principal cache is forbidden.
3. A deployment requiring immediate revocation must use online introspection
   or a server-side revocation/version check on each request. Local JWT
   signature verification alone cannot provide immediate revocation.
4. Directory unavailability fails closed. Do not fall back to token claims,
   stale cached grants beyond the documented bound, or an allow-all principal.
5. Multi-replica deployments must share authoritative state and revocation
   semantics; process-local caches must not create divergent authorization.

The host must state its maximum revocation propagation delay and test it.

## Resource and grant validation

The directory owns identity-to-principal and principal-to-role-assignment
resolution. The gateway composition root must additionally validate that the
organization, application, environment, and provider resource exist and that
the requested provider is registered within the authorized resource boundary.
A role assignment alone must not cause an arbitrary provider ID to resolve.

Unknown and unauthorized resources should produce indistinguishable public
responses where existence disclosure would enable enumeration. Internal audit
records may retain a bounded reason code without recording secrets or raw
telemetry.

## Persistence and transaction requirements

A production adapter should persist, at minimum:

- external identity link: issuer, subject, principal ID, link state, created
  and updated timestamps, and administrative actor metadata;
- principal eligibility state (active/disabled/suspended/deleted);
- role assignments with explicit organization/application/environment scope;
- grant/link revision or equivalent authorization version;
- audit events for link, unlink, disable, enable, membership, and grant
  mutations.

Enforce unique issuer/subject and referential integrity in storage. Security
mutations and their audit/outbox records must be committed atomically where
the host storage supports transactions. Use optimistic concurrency or an
equivalent mechanism to prevent lost updates. Do not store bearer tokens.

## Required conformance tests

Every host directory adapter must prove:

- exact issuer + subject matching, including same subject under two issuers;
- unknown identity and unlinked subject return null;
- disabled, suspended, and deleted principals return null;
- unlink takes effect immediately and relinking cannot inherit unintended
  grants;
- current grants are returned after role add, change, and revoke;
- organization, application, and environment grants remain parent-bound;
- malformed or orphaned assignments fail closed;
- cross-organization and same-ID cross-tenant requests are denied;
- directory/storage failure never grants access;
- cache invalidation and documented revocation propagation work across
  multiple gateway instances;
- concurrent link and grant mutations preserve uniqueness and audit
  consistency.

## Delivery boundary

G5 is complete only when a concrete host-owned persistence adapter, migration
and operational configuration exist, the conformance suite passes, and the
host documents its revocation guarantee. This repository's SPI and this
contract alone are not a production directory implementation. Keep database
choices and host-specific identity tables outside `tarsius_gateway`; the
framework-neutral package must remain reusable.
