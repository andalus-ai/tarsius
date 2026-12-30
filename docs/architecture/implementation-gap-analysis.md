# Tarsius Implementation Gap Analysis

Audit date: 2026-12-26
Baseline: source review of current `main`; this is a qualitative architecture audit, not a runtime verification.
Scope: repository tree, architecture docs, and selected core/provider/embed/persistence/alerting contracts.

## 1. Existing foundation

The repository already contains a meaningful Flutter/Dart modular implementation:
- Standalone Flutter console.
- Pure-Dart core domain and signal-specific provider SPIs.
- Prometheus, Loki and Tempo HTTP adapters.
- Simulated provider and operational-events-as-metrics adapter.
- Dashboard composition, panel registry and editor with preview/undo/redo.
- Tenun-backed chart/gauge abstraction.
- Flutter embed package with isolated Riverpod ProviderContainer.
- Local authentication provider, remote-auth client SPI and static development mode.
- Scoped client-side RBAC and audit UI/state.
- Pure-Dart alert engine, Flutter alert UI and webhook notification channel.
- Local key/value persistence with separate secret storage.
- Gamelan and Syirkah dashboard extensions.
- Alhambra host adapter and a minimal host example.

Preserve these implementations and improve their contracts rather than replacing them.

## 2. Findings

### A. Backend/control plane — absent
No server application, API gateway/BFF, durable multi-user control plane, or deployment control service exists in the inspected tree.

Impact: no trusted server-side authorization boundary, central registry, shared dashboard persistence, secure provider query proxy, or configuration federation.

Priority: critical before production multi-tenant/hybrid claims.

### B. Direct provider access — implemented, production risk
The HTTP provider base sends bearer tokens from client-side provider configuration and the README notes browser CORS requirements. The README recommends a production BFF, but that BFF is not implemented.

Impact: backend endpoints may be exposed; CORS is not authorization; client-held credentials can be extracted; direct provider access bypasses Tarsius RBAC.

Direction: complete the authenticated server-side query gateway with concrete durable directory/resource/audit adapters; local gateway for self-hosted/hybrid; provider secrets remain server-side.

A transport-neutral query SPI, dashboard/embed remote routing, a pure-Dart HTTP client adapter, and a framework-neutral server gateway application service are implemented. The gateway enforces trusted-principal RBAC checks, query bounds, scoped provider resolution, process-local concurrency limits, upstream timeouts, and redacted audit records. An optional Shelf HTTP binding now maps the HTTP client contract to the framework-neutral gateway with bounded request parsing and safe response mapping. An optional OAuth 2.0 introspection adapter validates active status, issuer, API audience, expiry and not-before claims. An optional OIDC adapter performs discovery, local JWT signature verification against a bounded JWKS cache, and unknown-key refresh for rotation. Both resolve issuer + subject through the shared `GatewayPrincipalDirectory` SPI; Tarsius roles are never copied from token claims. Authorization-code/PKCE login and refresh-token lifecycle remain outside these gateway packages. An optional persistent principal-directory service and tenant resource registry now exist as storage-neutral packages. The optional PostgreSQL adapter and versioned migrations implement the existing directory and registry store contracts, including transactional immutable outbox event writes; its PostgreSQL 16 integration workflow now passes formatting, analysis, migration, and database integration tests. The transport-neutral `tarsius_gateway_outbox` dispatcher and PostgreSQL lease store implement bounded at-least-once delivery with `SKIP LOCKED` claims, expiry/reclaim, fenced acknowledgements, retry/backoff, and dead-letter state. A host-supplied publisher, scheduler, metrics/alerting, retention and redrive policy remain required. Secret-backed provider resolution, resource-level grants beyond the current tenant hierarchy, distributed quotas, JWT revocation strategy, and live HTTP-client integration tests remain outstanding. See [Authorized Monitoring Query Boundary](authorized-monitoring-query-boundary.md).

### C. Tenant/resource model — partial
TarsiusScope models organization/application/environment. RoleAssignment adds optional organization/application/environment scoping. No complete first-class tenant, deployment, service, component or resource registry exists in the inspected core model.

Impact: organization may carry too much meaning; multiple deployments and service-level authorization are not fully represented; UI scope is not tenant isolation.

Direction: additive domain evolution. The optional gateway resource registry validates the current organization/application/environment hierarchy and provider bindings. Keep TarsiusScope as view/query context, not the complete security model; service/component resource grants and deployment identity remain future extensions.

### D. Provider registry — partial
Signal-specific interfaces are a good design. Provider resolution currently chooses the first registered provider implementing the requested type for @metrics/@logs/@traces. This depends on registration order unless deliberately controlled.

Direction: explicit primary provider per capability and scope; capability metadata/health; duplicate ID validation; lifecycle management; query budgets/timeouts/cancellation; separate configured provider type from runtime adapter.

### E. Provider query adapters — partial
Prometheus, Loki and Tempo adapters exist. Review URL prefix handling, query validation, response bounds, provider-specific response variants, partial errors, cancellation and timeout behavior. The HTTP helper uses a fixed timeout and returns part of provider error body; production errors should be structured and safely redacted.

Direction: adapter conformance suite per signal/provider, fixture-based tests and server-side query policy.

### F. Operational event ingestion — prototype/local
The event store is in-memory and events are intentionally not persisted by local persistence. Suitable for demo and embedded local scenarios, not durable production ingestion.

Direction: producer authentication/tenant binding, versioned schema, idempotency/deduplication, durable queue/store, retry semantics, dead-letter/quarantine, retention/redaction, replay, occurrence and ingestion times.

### G. KPI semantics — partial
Operational events are adapted to metric-like queries, allowing reuse of stat/gauge/time-series widgets. This is useful as a UI bridge, but five-step trailing-window semantics need formal tests for empty windows, late/duplicate events, event-time windows, units and aggregation.

Direction: define KPI types, freshness and aggregation. Do not force all business KPIs into Prometheus-like semantics.

### H. Extension SPI — narrow
MonitoringExtension currently contributes application ID and dashboard definitions only.

Direction: additive, versioned declarative manifest with capability-specific contributions for KPIs, event schemas, alert templates, panel/widget registrations, navigation, permissions and configuration. Do not execute arbitrary third-party code in-process.

### I. Persistence — local only
The persistence package binds local state through key-value storage and debounce saving. It is not a multi-user repository or server-backed configuration service.

Direction: preserve local mode. Gateway directory and resource registry expose storage-neutral contracts and have an optional PostgreSQL adapter with relational migrations, conditional revisions, consistent authorization snapshots, and transactional immutable audit/outbox writes. PostgreSQL 16 CI now passes migration, formatting, analysis, and database integration tests. The separate outbox dispatcher and PostgreSQL lease store provide at-least-once delivery; publisher transport, scheduling, secret references, backup/restore operations, retention/redrive, and cross-replica revocation measurements remain host responsibilities.

### J. Authentication/authorization — partial, server adapter added
Useful scoped permission concepts and client auth providers exist. The gateway now has optional OAuth 2.0 introspection and OIDC/JWKS JWT adapters. Introspection delegates cryptographic validation and revocation status to the authorization server; the JWKS adapter verifies signed JWT access tokens locally, with bounded key caching and refresh on unknown key IDs. Both check issuer/audience/time claims and map issuer + subject to a server-owned Tarsius principal. Neither provides browser login, refresh-token lifecycle, or immediate revocation for locally verified JWTs. Client checks cannot prevent direct backend access.

Direction: trusted service identity and server-side principal directory are implemented as storage-neutral services; the tenant resource registry validates hierarchical resource existence and provider bindings. Remaining: verified PostgreSQL integration CI, deny-by-default production embedding, outbox delivery and retention, JWT revocation strategy, finer resource grants, and measured cross-tenant revocation behavior across replicas.

### K. Alerting/incident lifecycle — prototype, durability gaps
The pure-Dart engine is separated from Flutter and has tests. The UI evaluates with a client-side timer and incident history is local. This is not a reliable distributed evaluator.

Direction: server/local data-plane evaluator with single-owner or lease coordination, durable incident state, outbox/retry/idempotent notifications, no-data/stale-data/error policies, rule versioning and tenant-scoped destinations.

### L. Hybrid deployment/federation — absent
No agent/gateway deployment artifacts, federation, configuration synchronization, signed agent identity, offline operation contracts or data-sharing controls are present.

Direction: local data plane first, then authenticated federation. Local collection/query/alerting must remain operational while disconnected.

### M. CI/repository governance — partial
GitHub Actions workflows now exist for the Alhambra adapter and its host example. Their existence does not establish that all packages are covered or that the latest runs have passed. A PostgreSQL 16 integration workflow covers the optional gateway persistence and outbox adapter, with successful formatting, analysis, migration, and integration-test evidence on the merged adapter milestone. A full repository CI matrix, dependency/release checks, and reproducible toolchain policy remain outstanding.

Direction: maintain contributor rules; CI for all pure Dart and Flutter packages; format/analyze/tests/dependency checks; reproducible toolchain; web and supported desktop/mobile builds; release validation for independently consumable packages.

The HTTP client package has focused request/response and failure tests and is
included in the query-client GitHub Actions workflow. Workflow inclusion is
not proof of a passing run; verify the run before treating the package as
validated.

The gateway package is included in the query-client GitHub Actions workflow with focused authorization, validation, routing, audit, and concurrency tests. Workflow inclusion is not proof of a passing run; verify the run before treating the package as validated.

CI run evidence (GitHub Actions history inspected 2026-12-21, 72 runs): 18 failed and 54 never left
`queued`; no run had succeeded. The failures were reproducible:

- `flutter pub get` failed for `tarsius_dashboard`, `tarsius_embed` and both Alhambra jobs. Those roots depend
  on `tarsius_ui`, which consumes `tenun` / `tenun_core` from git, while `tenun` requires a hosted `tenun_core`.
  Pub only permits that override at the resolution root, and only `apps/console` declared it. Every package that
  depends on `tarsius_ui` now carries the same override block.
- `dart format --set-exit-if-changed` failed in `tarsius_core` (and would have in `tarsius_dashboard` and the
  gateway / HTTP-client packages): 18 files had formatter drift. They are reformatted with their package's
  language version; the changes are line wrapping only.

Still open: the 54 queued runs suggest Actions capacity or runner configuration needs attention (not visible
from the repository); `tenun` is pinned to `ref: main`, so builds are not reproducible; the cleaner long-term fix
is for `tenun` to declare `tenun_core` with the same git source, which removes the need for overrides; analyze and
test jobs have still not been observed passing.

CI run evidence (GitHub Actions, inspected 2026-12-23): the runs now execute, and the remaining failures are
reproducible with the analyzer rather than environmental.

- **Resolved upstream:** `flutter pub get` no longer fails for packages that depend on `tarsius_ui` (the `tenun`
  git/hosted conflict); the `dependency_overrides` block is present where needed.
- **Fixed in this change (found by running `dart analyze`, not visible from CI step names):** six calls in
  `tarsius_core/test/rbac_test.dart` passed `scope` positionally to `can(permission, {scope})`, so that test file
  did not compile; `tarsius_gateway_directory/test/principal_directory_test.dart` declared
  `const now = DateTime.utc(...)` (not a const constructor), so it did not compile; unused imports in
  `tarsius_gateway/test/gateway_test.dart` and `tarsius_gateway_registry/lib/src/resource_registry.dart` are
  analyzer warnings, which fail `dart analyze`.
- **Fixed in this change:** ten packages' `analysis_options.yaml` include `package:flutter_lints/flutter.yaml`
  but did not declare it, which is an `include_file_not_found` warning and fails both analyzers; format drift in
  dashboard, gateway, gateway_directory and gateway_registry.
- **Still open:** `flutter analyze` results for dashboard, embed and Alhambra cannot be reproduced without the
  Flutter SDK (infos are fatal by default in `flutter analyze`, and `flutter_lints` will surface new ones); the
  `Test OIDC JWKS authenticator` step in the gateway workflow fails for a reason that is not visible without the job
  log; formatting drift will recur until a pre-commit or CI-side formatter is adopted.

### N. Console UX — implemented, tests written but not executed in the authoring environment
Implemented: dashboard-wide time range, panel menu (full screen, explore hand-off, copy query), stat trend
caption, refresh timestamp, labelled scope selectors, responsive navigation with alert badge, empty-dashboard
prompt, persisted theme mode, provider editing.

Explorers (second pass): per-series statistics table with show/hide and stable colours, CSV copy, log text
filter, session query history, and an "Add to dashboard" flow that turns an explorer query into a panel through
the editor (nothing is created until the editor is confirmed). The statistics and CSV logic live in
`tarsius_core` (`seriesStats`, `seriesToCsv`) and are unit-tested; the widgets have widget tests. Remaining
explorer gaps: query history is session-only and there are no saved queries; CSV is copy-to-clipboard only (no
file download); traces have no detail/waterfall view; logs have no context expansion or live tail.

Remaining: no golden or device-level visual tests; accessibility semantics exist for stat tiles only (charts,
gauges and status badges still need labels and keyboard traversal review); the dashboard time range and
explorer state are session-only; theme preference is per device, not per user; the panel menu's Explore action
is console-only by design and is not available to embeds.

## 3. Prioritized work

| Priority | Work | Reason |
|---|---|---|
| P0 | Authenticated server-side query gateway and authorization | Close direct-backend access risk |
| P0 | Scope/tenant model review | Avoid security-model lock-in |
| P0 | Remote persistence contract | Shared administration |
| P0 | Complete CI matrix and contributor governance | Reliable change safety |
| P1 | Provider resolution and adapter hardening | Reliability and multiple sources |
| P1 | Durable operational event ingestion | Production KPIs |
| P1 | Alert evaluator durability | Reliable incidents |
| P1 | Extension manifest evolution | Reusable application modules |
| P1 | Self-hosted data-plane packaging | Operational deployment |
| P2 | Hybrid federation/synchronization | Central management with local autonomy |
| P2 | Cross-framework SDK | Embed beyond Flutter |
| P2 | Advanced reporting/SLOs | Broader operational administration |

## 4. Verification limitations

This audit used repository source and documentation reads. It did not execute
Flutter/Dart commands, provider integration tests, browser tests or deployment
tests. The Alhambra adapter CI and example build must be treated as pending
until a successful GitHub Actions result is observed. Runtime findings must be
confirmed by tests before being treated as verified defects.

## 5. Acceptance standard

A milestone is complete only when implementation exists, public contracts/docs
agree, tests cover success and failure, tenant/security boundaries are tested,
CI evidence is available, migrations are documented, and no existing capability
was duplicated unnecessarily.
