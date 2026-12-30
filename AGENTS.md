# Tarsius Agent and Contributor Guide

## Product identity
Tarsius is the Andalus Observability Platform: a provider-agnostic, modular observability and operational monitoring platform. It must support standalone use, Flutter-native embedding, cross-framework integration, and centralized, self-hosted, and hybrid deployments.

The existing repository is the source of truth. Extend and consolidate existing capabilities before introducing new packages, abstractions, state stores, providers, or UI implementations.

## Required workflow
1. Inspect the relevant package, public exports, tests, dependents, and documentation before changing code.
2. Trace contracts end-to-end: domain model, provider SPI, state, UI, persistence, and embed/host integration.
3. Search for existing implementations before creating new ones. Extend the narrowest existing owner.
4. Add tests for behavior changes, including failure, authorization, lifecycle, and migration cases.
5. Run focused tests, then ./tools/test_all.sh and static analysis when supported. Report commands not run; never claim unexecuted checks passed.
6. Keep changes cohesive. Prefer one meaningful milestone/PR over many tiny PRs; do not combine unrelated work.
7. Update package READMEs, root README, examples, and architecture docs when public contracts change.

## Package boundaries
- tarsius_core owns pure-Dart domain types, stable contracts, query models, scope, and SPIs. No Flutter, Riverpod, HTTP clients, or concrete providers.
- tarsius_providers owns provider implementations, construction/registry, HTTP transport, and development/simulated adapters. No UI state.
- tarsius_dashboard owns dashboard composition, panel registration, scope/query state, and rendering orchestration.
- tarsius_ui owns reusable presentation primitives. Keep chart-engine dependencies behind Tarsius-owned widgets.
- tarsius_alerting owns pure-Dart rule evaluation and incident behavior. tarsius_alerts owns Flutter state and UI.
- tarsius_persistence owns storage adapters/binding. Preserve local mode, add remote persistence without making local preferences the production source of truth.
- tarsius_auth owns Flutter authentication/session UI and client-side access integration. Server-side authorization remains mandatory.
- tarsius_gateway owns framework-neutral server query authorization; optional `tarsius_gateway_*` packages adapt trusted identity, HTTP, persistence, and deployment services without duplicating core principals or RBAC.
- `tarsius_gateway` owns the shared `GatewayPrincipalDirectory` SPI for mapping verified external issuer/subject identities to Tarsius-owned principals.
- `tarsius_gateway_outbox` owns transport-neutral at-least-once outbox delivery contracts and a bounded dispatcher. Hosts own publisher transports, scheduling, and shutdown; publishers/consumers deduplicate by event ID.
- `tarsius_gateway_postgres` is an optional server-side adapter implementing the directory, registry, and outbox store SPIs. Keep PostgreSQL out of core, gateway services, Flutter, and embedded profiles; hosts own pool lifecycle, credentials, migrations, publisher transports, and scheduling.
- `tarsius_gateway_oauth` validates access-token status through OAuth 2.0 introspection; `tarsius_gateway_oidc` validates signed JWT access tokens through OIDC discovery and JWKS. Both resolve identities through `GatewayPrincipalDirectory`; never map arbitrary token role claims directly to Tarsius permissions.
- tarsius_embed owns Flutter embedding and isolated host state. Do not couple it to console-only navigation.
- apps/console composes packages; domain logic should not migrate into the console.
- New backend, agent, gateway, or cross-framework SDK modules must have explicit dependency boundaries and must not force Flutter dependencies into pure-Dart contracts.

## Provider and signal rules
- Keep metrics, logs, traces, events, and future signals capability-oriented. A provider implements only capabilities it supports.
- Preserve native query escape hatches (PromQL, LogQL, TraceQL) alongside portable query contracts. Do not pretend different signal backends have identical semantics.
- Provider discovery uses declared capabilities, not assumptions based only on names or registration order.
- Never expose backend credentials to browser/mobile clients. Production integrations route through an authenticated server-side gateway/BFF or a secured local data plane.
- Apply query timeouts, range/step/limit bounds, response-size limits, cancellation where possible, and safe error redaction.
- Keep high-cardinality identifiers out of metric labels. Use logs, traces, and event records for detailed identifiers.

## Multi-tenancy and security
- Organization, tenant, application, environment, deployment, service, and resource are distinct concepts.
- Client-side permission checks are UX/defense-in-depth only. Every server API, query proxy, event ingestion endpoint, and administrative operation enforces authorization independently.
- Tenant scope is derived/validated from authenticated identity and server-side grants, not trusted from arbitrary client scope fields.
- Role-assignment scope follows organization → application → environment: application grants require an organization, and environment grants require both organization and application. Malformed legacy assignments must fail closed; never treat an app/environment identifier without its parent as a cross-tenant wildcard.
- Secrets use a dedicated secret store. Never serialize tokens into ordinary configuration, logs, diagnostics, examples, or dashboard documents.
- Embedding uses explicit origin policy and short-lived scoped credentials. Production must not default to allow-all access.
- Redact sensitive log/trace attributes and payloads; document retention and data residency.

## Control plane and data plane
- Separate management/configuration from telemetry ingestion, storage, query, and local alert evaluation.
- A disconnected local data plane continues collection and local alert evaluation when the control plane is unavailable.
- Do not require telemetry to transit a central service unless the deployment explicitly chooses that topology.
- Federation/synchronization must be authenticated, observable, retryable, idempotent, and explicit about what data is shared.
- Tarsius is not the source of truth for host-application business transactions. Consume operational events and expose monitoring, not transactional write ownership.

## Operational extensions
- Evolve MonitoringExtension compatibly rather than duplicating dashboard mechanisms.
- Use versioned declarative manifests for dashboards, widgets, KPIs, event schemas, alert templates, navigation, and permissions.
- Do not execute arbitrary third-party code in the core process. Trusted in-process extensions and external API integrations are different trust levels.
- Gamelan, Syirkah, and future applications integrate through stable contracts, not console internals.

## UI, charts, and embedding
- Preserve the existing Tenun-backed chart abstraction. Do not add a second chart engine without a documented capability gap and ADR.
- Keep simple/lite visualization paths available; advanced animation/3D must not make basic dashboards heavier by default.
- Keep widgets provider-agnostic and accessible. Dispose query/state lifecycles correctly.
- Flutter embedding remains first-class. Cross-framework support is additive and must not force React/web dependencies into Flutter packages.
- Embedded state remains isolated, with explicit configuration and lifecycle semantics.

## Compatibility and quality
- Prefer additive, semantically versioned APIs. Document breaking changes and migrations.
- Avoid duplicate domain models, parallel registries, multiple sources of truth, and speculative abstractions.
- Add deterministic tests for time-dependent alerting, retry/idempotency, persistence migrations, provider failures, and scope isolation.
- Do not put secrets, customer identifiers, or production endpoints in fixtures.
- Keep files focused; the approximately 250-line guideline is a review heuristic, not a reason to fragment cohesive code.
- Update dependency overrides and examples consistently when changing Tenun/shared dependencies.

## Documentation and audit discipline
Architecture decisions belong in docs/architecture and ADRs in docs/adr. Package usage belongs in package READMEs. Root README is an entry point, not the only specification.

Classify audit findings as implemented and tested, implemented but incomplete, documented only, absent, or unsafe/inconsistent. Never describe planned capabilities as implemented.
