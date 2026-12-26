# tarsius_gateway_directory

Pure-Dart implementation of Tarsius' server-side principal directory service
and external identity-link lifecycle.

## Responsibility

- Implements `GatewayPrincipalDirectory` over a host-supplied durable store.
- Resolves the exact verified issuer + subject pair to an active Tarsius
  principal and its current role assignments.
- Supports audited link, unlink, disable/suspend/enable, and assignment
  replacement operations.
- Rejects malformed principals, unknown built-in roles, invalid scope
  hierarchy, and duplicate assignments.
- Keeps token validation in `tarsius_gateway_oauth` /
  `tarsius_gateway_oidc`; token claims never create Tarsius grants.

## Storage adapter boundary

The package intentionally does not choose a database. Implement
`GatewayDirectoryStore` using the host's persistence technology. The adapter
must provide:

1. A unique constraint on the exact (issuer, subject) pair and a foreign key
   to the Tarsius principal.
2. Consistent reads of identity link, principal status, current assignments,
   and authorization revision.
3. Atomic link/unlink/status/grant mutations with a redacted audit/outbox
   event in the same transaction.
4. Monotonically increasing principal authorization revisions.
5. Cross-replica consistency and documented revocation propagation.
6. No token or secret persistence.

The optional `tarsius_gateway_postgres` package supplies a PostgreSQL
implementation and migration without adding a database dependency to this
service package. The host still owns migration execution, connection lifecycle,
outbox delivery, backups, and its revocation guarantee. Do not claim production
durability until its database integration suite passes in the target environment.

## Lifecycle semantics

- Unknown or unlinked identities resolve to null.
- Disabled, suspended, and deleted principals resolve to null.
- Unlink removes only the identity association; it does not delete the
  principal or reassign its grants.
- Relinking must be an explicit administrative operation and cannot transfer
  grants between principal IDs.
- Assignment replacement is all-or-nothing and preserves the
  organization → application → environment hierarchy.
- Store failures propagate; callers must fail closed. Do not fall back to
  cached claims or a stale authorization snapshot.

## Usage

```dart
final directory = PersistentGatewayPrincipalDirectory(store: postgresStore);

final authenticator = OidcJwksAuthenticator(
  issuer: Uri.parse('https://identity.example.com'),
  expectedAudience: 'tarsius-api',
  principals: directory,
);
```

The example's `postgresStore` is a host implementation of
`GatewayDirectoryStore`, not a class supplied by this package.

## Verification

Run `dart test` from this package. The package tests lifecycle behavior and
validation using a deterministic fake store; production adapters must add
database integration tests for constraints, transactions, concurrency, and
multi-instance revocation.
