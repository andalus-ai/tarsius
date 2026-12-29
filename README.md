# Tarsius Observability Platform 

Provider-agnostic observability and operational monitoring, built as small
packages so it can run standalone **or be embedded** in Gamelan, Syirkah or any
Flutter app.

## Packages (dependency direction: top → bottom)

| Package | Depends on Flutter? | Responsibility |
|---|---|---|
| `apps/console` | yes | Standalone console: dashboards, explorers, provider admin |
| `packages/tarsius_embed` | yes | Embedding SDK: `TarsiusEmbeddedDashboard`, `TarsiusEmbeddedPanel` (isolated state) |
| `packages/tarsius_auth` | yes | Sign-in, session, RBAC wiring, audit trail, user admin UI |
| `packages/tarsius_editor` | yes | Visual dashboard editor with live preview and undo/redo |
| `packages/tarsius_persistence` | yes | Restore/save dashboards, rules, providers, scope, incidents |
| `packages/tarsius_alerts` | yes | Alert state, Alerts page, rule editor, summary badge |
| `packages/tarsius_alerting` | no | Alert rules, incident engine, notification channels |
| `packages/tarsius_dashboard` | yes | Riverpod state, panel registry, dashboard grid, scope/refresh controls |
| `packages/tarsius_ui` | yes | Visuals: Tenun-backed time-series chart and gauge, stat, badge, cards (no Riverpod) |
| `packages/tarsius_providers` | no | Prometheus / Loki / Tempo adapters, simulated provider, registry |
| `packages/tarsius_gateway` | no | Framework-neutral server query gateway, authorization and trusted principal-directory SPI |
| `packages/tarsius_gateway_oauth` | no | OAuth 2.0 token-introspection authenticator |
| `packages/tarsius_gateway_oidc` | no | OIDC discovery and JWKS-backed JWT access-token authenticator |
| `packages/tarsius_gateway_directory` | no | Persistent principal-directory service and external identity-link lifecycle over a host storage adapter |
| `packages/tarsius_gateway_registry` | no | Tenant resource registry and gateway provider-scope enforcement over a host storage adapter |
| `packages/tarsius_gateway_outbox` | no | Transport-neutral leased outbox dispatcher and delivery contracts |
| `packages/tarsius_gateway_postgres` | no | Optional PostgreSQL stores, migrations and leased audit/outbox delivery state for the gateway control plane |
| `packages/tarsius_gateway_shelf` | no | Optional Shelf HTTP binding for gateway routes |
| `packages/tarsius_http_client` | no | Remote `MonitoringQueryClient` HTTP adapter |
| `packages/tarsius_core` | no | Domain model, query contracts, provider & extension SPIs |

## Key design points
- **Provider SPI split by signal**: `MetricsProvider`, `LogsProvider`, `TracesProvider`
  are separate interfaces; a backend implements only what it supports.
- **Provider-agnostic dashboards**: panels target `@metrics`/`@logs`/`@traces`
  (primary provider with that capability) or an explicit provider id.
- **Scope templating**: `{{application}}`, `{{environment}}`, `{{organization}}` in any query.
- **Panel registry**: override `panelBuildersProvider` to add/replace panel types.
- **Extensions** (`MonitoringExtension`) contribute read-only dashboards per application
  (see `apps/console/lib/extensions/`).
- **Embedding**: each embed owns an isolated `ProviderContainer` — no shared state or
  timers with the host app.
- **File discipline**: one concern per file; no file above ~250 lines.

## Run
```bash
./tools/bootstrap.sh              # generates platforms, pub get
cd apps/console && flutter run -d chrome
./tools/test_all.sh
```
The app starts on a **Simulated** provider (no infrastructure). Open *Providers* →
*Add provider* to connect real Prometheus / Loki / Tempo, then *Make primary*.
Browser clients need CORS enabled on those backends (or route through a gateway).
In production, point providers at your Observability API/BFF rather than the
telemetry backends directly, so credentials never reach the client.

## Console UX
- **Dashboard-wide time range** (chip beside the refresh controls): charts and lists follow it, with a
  resolution that scales with the range; stat, gauge and status panels keep their short windows because
  they show *current* values.
- **Panel menu (⋮):** view full screen (shares the caller's providers, so it also works inside an embed),
  **Explore** (opens the matching explorer with the query, window and scope variables pre-filled; only
  offered where the host has explorers and the user holds `explore:use`), and copy query. The menu steps
  aside while a dashboard is in edit mode.
- **Stat panels** show a trend against the start of the window; status panels summarise "3 of 4 down".
- **Refresh controls** show when data was last refreshed; scope selectors are labelled and limited to what
  the signed-in user may open.
- **Responsive navigation:** rail on wide screens, bottom bar for up to five sections, drawer beyond that;
  the Alerts destination carries a live count of active incidents.
- **Empty dashboards** offer "Add your first panel" (editors only); new dashboards no longer open blank.
- **Theme:** system / light / dark toggle in the app bar, persisted by `tarsius_persistence`.
- **Providers** can be edited (name, URL, token) after creation; a blank token keeps the saved one.
- **Explorers lead somewhere:**
  - *Metrics:* beside the chart, a sortable per-series table (last / min / max / avg). Clicking a row hides or
    shows that series; the others keep their colours. **Copy CSV** puts the raw data on the clipboard.
  - *Add to dashboard* (metrics, logs, traces; only for people who may edit dashboards): choose an existing or
    new dashboard, adjust the panel in the editor with its live preview, then add it. Cancelling creates nothing.
  - *Logs:* case-insensitive text filter over the line and its labels, next to the level filter.
  - *Recent queries* menu per explorer (this session, newest first, no duplicates, last ten).
- Fixed: the explorer window dropdown asserted on non-preset windows (for example a 30-minute panel).

## Authentication and access control
`tarsius_core` defines 15 permissions (`dashboard:write`, `explore:use`, `alerts:manage`, `incidents:manage`,
`providers:manage`, `users:manage`, `audit:read`, …), five built-in roles (viewer, auditor, developer, operations
engineer, platform admin) and **scoped role assignments** (application × environment, null = all). Providers,
users, audit and data reset are *global* permissions: only an unscoped assignment grants them.
- **Backends** (`AuthProvider` SPI): `LocalAuthProvider` (PBKDF2-SHA256 salted hashes, first-run admin
  setup with no default password, lock-out with back-off, session token in secure storage, last-admin
  protection, user admin UI), `RemoteAuthProvider` (your server/BFF: `POST /auth/login`,
  `GET /auth/session`, `POST /auth/logout` — see its doc comment), `StaticAuthProvider` (dev:
  `--dart-define=TARSIUS_AUTH_OFF=true`, runs as admin, never ship). A browser-based OIDC sign-in provider would implement this client SPI separately; the gateway OIDC adapter below validates API access tokens on the server.
- **Enforcement points:** navigation, edit/manage controls, scope selector (only permitted apps/environments),
  query providers (`AccessDeniedException` in panels), alert evaluation (rules outside your access are skipped)
  and incident lists. Feature packages only know `AccessChecker`; embeds default to allow-all.
- **Audit trail** (`audit:read`): sign-ins/outs/failures, user changes, and dashboard / alert-rule /
  provider / incident-acknowledge changes (recorded by watching state), 500 events kept.
- **Honest limits:** client-side checks guard the UI and queries issued by this app; they cannot stop someone
  who calls Prometheus/Loki directly. Real enforcement needs the server/BFF to validate the session token and
  apply the same roles. Local persistence (dashboards, rules) is per device, not per user.

## Server-side query gateway

The pure-Dart `tarsius_gateway` package applies Tarsius RBAC to server-side
metrics, logs and traces queries. It exposes `GatewayAuthenticator`,
`GatewayPrincipalDirectory`, `ScopedProviderResolver`, and
`GatewayAuditSink` contracts without depending on Flutter or an HTTP
framework.

Choose one optional server authenticator at the composition root:

- `tarsius_gateway_oauth`: OAuth 2.0 RFC 7662 introspection for opaque tokens
  or providers where online revocation checks are required.
- `tarsius_gateway_oidc`: OIDC discovery and local JWT access-token signature
  verification against a bounded JWKS cache, with refresh on unknown key IDs.
  Local JWT verification does not provide immediate revocation.
- `tarsius_gateway_shelf`: optional Shelf binding for the versioned query
  routes. Other server frameworks can bind the same gateway service directly.

Both identity adapters resolve the verified issuer + subject through the
shared `GatewayPrincipalDirectory`; role and scope grants remain Tarsius-owned
and are never copied from arbitrary token claims. The host must still provide
a trusted principal directory, scope/resource grant validation, server-side
provider secrets, durable audit storage, and distributed quotas. These
packages do not by themselves constitute a complete production BFF.

`tarsius_gateway_directory` provides the storage-neutral principal-directory
service and identity-link lifecycle. `tarsius_gateway_registry` provides the
storage-neutral tenant resource registry. `tarsius_gateway_postgres` implements
both store contracts with relational constraints, current grant snapshots,
conditional revisions, and transactional audit/outbox writes. Its PostgreSQL 16
CI workflow verifies both migrations, formatting, analysis, and integration
tests. The host still owns pool lifecycle, credentials, TLS, backup/restore,
and cross-replica revocation guarantees.

`tarsius_gateway_outbox` provides a transport-neutral bounded dispatcher with
lease fencing, capped retry/backoff, and dead-letter handling. The PostgreSQL
adapter uses `FOR UPDATE SKIP LOCKED` and keeps immutable event facts separate
from mutable delivery state. Delivery is at-least-once, so publishers and
consumers must deduplicate by event ID. Hosts provide the publisher transport,
scheduler, metrics/alerting, retention, and redrive authorization. See
[Gateway Outbox Delivery](docs/architecture/gateway-outbox-delivery.md).

`tarsius_gateway_registry` adds live resource-aware authorization. Configure `RegistryGatewayAuthorizationGuard` alongside `RegistryScopedProviderResolver` so scoped grants are checked against active resource anchors and target provider ownership is checked before provider resolution. Each registry validation uses one host-provided authorization snapshot for the full resource path and optional exact provider binding. G6.6 adds a final grant-and-provider revalidation after provider resolution and immediately before upstream query dispatch. A registry outage, denial, or checkpoint timeout fails closed; the checkpoint narrows but does not eliminate the revocation race and does not cancel already-dispatched work.

See [Authorized Monitoring Query Boundary](docs/architecture/authorized-monitoring-query-boundary.md), [Gateway Resource Store Contract](docs/architecture/gateway-resource-store-contract.md), and [Gateway Execution Authorization Checkpoint](docs/architecture/gateway-execution-authorization-checkpoint.md)
for integration and security constraints.

The gateway also exposes an optional per-query execution context for cooperative provider cancellation and deadlines. Providers can opt in per signal; legacy adapters remain compatible but cannot be forcibly cancelled. See [Gateway Provider Execution Context](docs/architecture/gateway-provider-execution-context.md). Prometheus, Loki and Tempo can additionally abort their individual upstream HTTP requests through opt-in gateway adapters; see [Provider HTTP Request Cancellation](docs/architecture/gateway-provider-http-cancellation.md).

## Dashboard editor
`tarsius_editor` edits user dashboards in place (edit/toggle in the Dashboards toolbar): add a panel (type picker →
editor dialog with **live preview** running the real query), edit, move earlier/later, duplicate, delete,
rename, create/duplicate/delete dashboards, **undo/redo** (30 steps). Extension dashboards are read-only;
*Duplicate to edit* makes an editable copy. Panel changes are saved by `tarsius_persistence` automatically.
- Pure operations and validation live in `tarsius_core/dashboard_ops.dart` (tested with `dart test`).
- `DashboardView` stays editor-agnostic via `panelDecoratorProvider`; the console adds `editorOverrides`
  to draw the edit controls. Embeds don't include them, so embedded dashboards are never editable.
- Layout is a 12-column flow grid: width is 1–12 columns, order is list order (no free-form dragging).

## Persistence
`tarsius_persistence` restores saved state at startup as provider overrides and saves changes (300 ms
debounce) through `persistenceBinderProvider`. Saved: user dashboards, alert rules, provider configs,
selected scope, refresh interval and incident history (active incidents resume without duplicates).
Not saved: operational events (they belong to your backend) and extension dashboards (code).
- Storage is the `KeyValueStore` SPI (`tarsius_core`): `SharedPreferencesStore` for data, and a separate
  store for **secrets**. Provider bearer tokens are written only to the secret store (the console uses
  `flutter_secure_storage`); the data store never contains them.
- Each document is versioned; unreadable data is copied to `<key>.corrupt`, reported in a banner, and
  the defaults apply, so a bad save can't prevent startup.
- *Reset saved data* (⋮ menu) clears everything. Swap in a server-backed `KeyValueStore` for shared state.

## Alerting and incidents
`tarsius_alerting` (pure Dart) evaluates `AlertRule`s: per series, `value <cmp> threshold` for N consecutive
evaluations opens an **incident** (open → acknowledged → resolved). Recovery, a disabled/removed rule or a
vanished series auto-resolves. Provider errors are shown on the rule and never open or close incidents.
Rules query any metrics provider (including `ops-events`) in their own scope. `NotificationChannel`s
deliver `opened`/`acknowledged`/`resolved` events: `CallbackChannel` (in-process) and `WebhookChannel`
(JSON POST). `tarsius_alerts` adds Riverpod state (30 s timer + on rule change), the Alerts page, rule editor and
the `AlertSummaryBadge`. Configure channels by overriding `notificationChannelsProvider`:
```dart
notificationChannelsProvider.overrideWithValue([
  WebhookChannel(name: 'ops', url: Uri.parse('https://hooks.example.com/tarsius')),
])
```

## Operational events and KPIs
Business facts (workflow completed, approval finished) flow through the `EventStore` SPI
(`tarsius_core`), in-memory implementation in `tarsius_providers`. `OperationalEventsProvider`
exposes the store as a metrics source (`ops-events`), so KPI panels reuse the stat / gauge /
time-series widgets. Query language (values use a trailing 5-step window):
```
count(workflow.execution.completed{application=gamelan,status=failed}) by workflow
rate(type{...})   sum(type{...} @attr)   avg(type{...} @durationMs)   ratio(type{status=failed})
```
`application` / `environment` matchers are scope; other matchers filter attributes (and are the
numerator of `ratio`). A host app reports events with `store.append(OperationalEvent(...))` and
passes the same store to `TarsiusEmbedConfig(eventStore: store)`. The `eventStream` panel lists recent
events. The console seeds and streams demo events (`features/demo/demo_feed.dart`).

## Charts: Tenun
`TimeSeriesChart` and `ArcGauge` are rendered by [tenun](https://github.com/andalus-ai/tenun)
behind TARSIUS's own widget API; only `tenun_line_config.dart` and `arc_gauge.dart` import Tenun.
- Tenun is a git dependency; the **root app must override `tenun` and `tenun_core`**
  (see `apps/console/pubspec.yaml`). Host apps embedding `tarsius_embed` need the same overrides.
- Tenun's line chart is category-based with a 0-based Y axis and integer labels, so
  `chart_scale.dart` rescales values (s→ms, 0..1→%, k/M/B, milli/micro) and shows the
  unit as a caption; `series_alignment.dart` resamples all series onto one shared time grid.
- `tenun_pro` is not used: nothing in this slice needs it. Financial/Gantt/heatmap
  panels could use it later (license required).
