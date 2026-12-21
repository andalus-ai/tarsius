# Tarsius Platform Architecture

Status: target architecture and implementation guide
Product direction: observability + operational administration
Deployment direction: centralized, self-hosted, and hybrid

## 1. Product boundary
Tarsius provides reusable observability and operational monitoring for Andalus products and external applications. It is not a telemetry storage engine, not the owner of host-application transactions, and not a replacement for provider-native query languages.

Two domains share one product:
- Technical observability: metrics, logs, traces, service health, infrastructure, alerts.
- Operational monitoring: business events, KPIs, workflow/project status, incidents and service-level objectives.

Keep storage and ownership appropriate to each signal. Metrics/logs/traces remain in purpose-built telemetry backends. Host applications remain authoritative for business transactions. Tarsius consumes operational events and maintains derived monitoring projections.

## 2. Control plane and data plane
The control plane owns organization/tenant/application/environment/deployment registration, provider and integration metadata, dashboard definitions, access policy, alert configuration, extension manifests, deployment registration and permitted federation configuration. It must not be required for local collection, local querying, or local alert evaluation.

The data plane owns telemetry collection/routing, signal processing, provider access, local query execution, local alert evaluation and local health reporting. It can be deployed per host, cluster, customer, region or environment.

Use existing systems rather than rebuilding storage engines:
- OpenTelemetry Collector for receiving, processing and exporting telemetry.
- Prometheus-compatible systems for metrics.
- Loki-compatible systems for logs.
- Tempo/Jaeger-compatible systems for traces.
- Other systems through capability-specific adapters.

The current Flutter console and Flutter embedding packages remain first-class clients. Cross-framework consumers use stable APIs; Web Components/JavaScript SDK can follow after API contracts stabilize. React is optional, not a core dependency.

## 3. Deployment profiles
Centralized: shared control plane and shared or logically/dedicated-isolated data plane. Tenant isolation, quotas, retention, authorization and data residency must be explicit.

Self-hosted: control plane and data plane run inside the customer boundary and operate without Andalus-hosted dependencies.

Hybrid: local data plane performs collection, storage/query and local alert evaluation. Central control plane may distribute signed configuration and receive selected health, metadata or aggregates. Raw telemetry is not copied centrally by default.

Hybrid requirements:
- Local operation during central connectivity loss.
- Bounded, retryable and idempotent synchronization.
- Explicit outbound destinations and data-sharing policy.
- Mutual authentication and key rotation.
- Local retention and backpressure behavior.
- Drift detection and configuration versioning.
- Clear conflict ownership: control plane owns centrally managed configuration; data plane owns local runtime state and telemetry.
- No silent loss when queues fill; expose dropped-data counters and health.

## 4. Existing package boundaries
Preserve and evolve:
- tarsius_core: pure-Dart models and SPIs; no Flutter/concrete providers.
- tarsius_providers: Prometheus/Loki/Tempo/events implementations and transport.
- tarsius_ui: reusable visualization primitives; Tenun behind Tarsius-owned widgets.
- tarsius_dashboard: dashboard state, panel registry and rendering.
- tarsius_editor: dashboard authoring using dashboard contracts.
- tarsius_alerting: pure-Dart alert evaluation.
- tarsius_alerts: Flutter alert UI/state.
- tarsius_persistence: storage adapters and bindings.
- tarsius_auth: Flutter auth/session UI and client integration.
- tarsius_embed: Flutter embedding and isolated host state.
- apps/console: composition only; avoid domain logic here.

Do not create a second dashboard engine, provider registry, alert engine, chart abstraction, auth model or persistence framework without proving the existing owner cannot satisfy the requirement.

## 5. Provider contracts and query model
Keep signal capabilities independent: metrics, logs, traces and future signals are optional capabilities. Provider identity and provider capability are separate.

Adapters declare stable type/instance identity, supported capabilities, health behavior, query limits/timeouts, authentication/TLS requirements, native query support, optional portable query support, cancellation and lifecycle behavior.

The existing MetricsProvider, LogsProvider and TracesProvider split is the right direction. Review provider resolution so capability selection is explicit and deterministic; do not rely on first registration order as production primary-provider policy.

Preserve native query support. A common result envelope may carry signal type, source metadata, timing, warnings and provider-native metadata, but must not erase backend semantics.

## 6. Resource and scope model
Keep these concepts distinct:
- Organization: commercial/administrative owner.
- Tenant: security and data isolation boundary.
- Application: product/workload being observed.
- Environment: development, staging, production, etc.
- Deployment: a particular rollout/installation.
- Service: independently observable runtime service.
- Component: part of a service.
- Resource: host, container, pod, database, queue or other observed entity.

Current TarsiusScope (organization/application/environment) is a useful UI/query scope, not a complete resource registry or tenant-isolation model. Evolve additively and define tenant/deployment/service/resource representation.

Map OpenTelemetry resource attributes consistently. Use established semantic conventions where applicable and a documented Tarsius namespace for product-specific attributes. Avoid high-cardinality identifiers as metric labels; put request/workflow execution identifiers in trace/log/event attributes.

## 7. Operational events and KPIs
Host applications remain source of truth for transactions. Tarsius receives versioned operational event contracts and derives monitoring views.

Production ingestion requires authenticated producer identity and tenant binding, schema/version validation, event identity/idempotency key, occurrence and ingestion times, bounded payload/attributes, retry-safe acknowledgments, durable queue/store, dead-letter/quarantine, retention/redaction and replay policy.

The current in-memory EventStore is useful for demo/tests and embedded local scenarios, not durable multi-instance ingestion. Add a server-backed implementation behind a stable contract rather than expanding the in-memory store into a database.

KPI definitions declare units, aggregation, window, dimensions, freshness, source and ownership. Distinguish gauges, counters, rates, ratios and histograms. Do not force every business KPI into interchangeable metric-series semantics.

## 8. Dashboard and extension model
Dashboards are versioned declarative documents. Panels reference signal capabilities or an explicit provider instance. Validate schema, provider permissions, query range/step/limit, supported panel types and extension compatibility.

Extend the existing dashboard/panel registry rather than adding another widget framework.

Evolve MonitoringExtension additively. Current dashboard-only contribution is a useful first slice. Future declarative manifest capabilities may include dashboards/templates, panel/widget registrations, KPI definitions, operational event schemas, alert templates, navigation, permission requirements and configuration UI/API.

Trusted in-process Dart extensions and external service integrations are different trust boundaries. Do not execute arbitrary downloaded code in the console or backend.

## 9. Persistence
Keep local persistence for offline development, single-user use and local embedded preferences. Add remote repositories for shared multi-user operation.

Separate control-plane configuration, local data-plane runtime state, telemetry data owned by telemetry backends, operational event ingestion/projections, and audit records.

Use versioned schemas and explicit migrations. Provider credentials belong in a secret store and should be referenced by secret identifiers, not copied into dashboard or ordinary configuration documents. Define concurrency/version behavior for shared dashboard edits.

## 10. Security
The Flutter client is not a security boundary. Production requires a server-side API/query gateway that authenticates users and service identities, derives tenant scope from trusted identity, authorizes every operation, validates query constraints and proxies requests to providers.

Required controls: OIDC/OAuth2 and service identity; server-side RBAC/ABAC; tenant isolation; backend-only telemetry credentials; TLS/optional mTLS; short-lived scoped embedding credentials; explicit origin policy/CSP; query budgets/rate limits/timeouts; durable audit; log/trace redaction and retention; secret rotation/revocation.

The current AllowAllAccess behavior is acceptable only as explicit local/demo default. Production embedding must require explicit access policy.

## 11. Operational resilience
Tarsius must monitor itself: collector health, ingestion lag, dropped telemetry, provider query failures, query latency, alert evaluation lag, notification failures, persistence failures, queue depth and synchronization status.

A disconnected control plane must not stop local data-plane collection or alerting. Define backpressure and storage-full behavior. Never silently discard telemetry.

## 12. Recommended implementation sequence
1. Audit/harden existing client packages; add contributor guidance and architecture records.
2. Define tenant/resource/query/security contracts and provider capability resolution.
3. Introduce server-side API/BFF and remote persistence with enforced authorization.
4. Implement durable operational event ingestion and KPI projections.
5. Evolve extension manifests and panel/widget contribution contracts.
6. Add local data-plane packaging and deployment health reporting.
7. Add control-plane federation and hybrid synchronization.
8. Add cross-framework SDKs after API and embedding contracts stabilize.

Each phase requires tests, migration notes, security review and evidence. Do not represent planned backend or hybrid functionality as implemented.
