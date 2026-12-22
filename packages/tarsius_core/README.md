# Tarsius Core

Pure-Dart domain models and stable contracts shared by Tarsius applications,
embeds, providers, and server-side adapters. This package has no Flutter,
Riverpod, HTTP transport, or concrete storage dependency.

## Main contracts

- Monitoring scopes, time ranges, and typed metrics/logs/traces queries.
- Signal and provider SPIs.
- Principals, role assignments, permissions, and access-checking contracts.
- Authentication, persistence, audit, and extension interfaces.

## Authorization scope hierarchy

A `RoleAssignment` follows the resource hierarchy
**organization → application → environment**:

- No scope fields means a global assignment.
- An organization without application or environment grants within that
  organization.
- An application assignment must include its owning organization.
- An environment assignment must include both its organization and application.

Assignments missing a required parent are malformed and fail closed. Older
application/environment assignments without an organization must be migrated
by adding the owning organization; do not rely on application or environment
IDs being globally unique. Server authorization must evaluate the complete
`TarsiusScope`. `canAnywhere` is for UI discovery and is not a substitute
for a server authorization decision.

## Usage

Import `package:tarsius_core/tarsius_core.dart` to use the public contracts.
