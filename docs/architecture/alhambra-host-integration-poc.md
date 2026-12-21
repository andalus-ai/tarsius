# Tarsius × Alhambra Host Integration Proof of Concept

Status: adapter, host example, and lifecycle test scaffold added; CI/toolchain verification remains pending.
Target: `andalus-ai/tarsius` on top of `andalus-ai/alhambra`.
This document is based on the inspected public package manifests, APIs and starter-host example in both repositories. It is not a claim that the integration has been compiled or tested.

## Decision

Tarsius is an observability product built on Alhambra. It consumes only the Alhambra packages needed for its host UI, compiled extension lifecycle and optional shared adapters. Tarsius retains ownership of its observability domain, telemetry providers, dashboards, alerting and backend.

Dependency direction:

`Tarsius application / adapter -> selected Alhambra public packages`

`Tarsius UI and host adapter -> Tarsius domain/application ports`

Alhambra must not depend on Tarsius or import Tarsius-specific domain types.

## 1. First proof-of-concept outcome

Compose one existing Tarsius dashboard inside an Alhambra host as a compiled Alhambra plugin. The host supplies authorized monitoring data through Tarsius-owned interfaces. The plugin contributes one view and one navigation entry. The existing standalone Tarsius console continues to work unchanged.

The initial code scaffold now exists in `packages/tarsius_alhambra`: it implements `AlhambraPlugin`, contributes one dashboard view and one navigation entry, and wraps the existing `TarsiusEmbeddedDashboard`. The package pins Alhambra's plugin API to commit `8d503f6c70d42247e6cc20a00b551e8d4b8c07b2`. A minimal host app now lives in `packages/tarsius_alhambra/example`; a package test drives activation and shutdown through `PluginHostLifecycle` and checks owner-scoped contribution cleanup. GitHub Actions now checks the package and builds the example. These checks have not yet completed successfully, so compilation and runtime compatibility remain unverified.

The first vertical slice is intentionally narrow:

1. Alhambra host starts its plugin runtime using the documented `PluginHostLifecycle` pattern.
2. A Tarsius adapter implements `AlhambraPlugin`.
3. The adapter registers a `ViewContribution` and `NavigationContribution`.
4. The view renders the existing Tarsius dashboard widget.
5. Tarsius receives scope, provider/query access and dashboard definitions from the host composition root.
6. Deactivation disposes only resources owned by the adapter; Alhambra runtime removes owner-scoped UI contributions.

No Tarsius backend, telemetry collector, agent, marketplace or remote plugin loader is part of this first slice.

## 2. Select only the Alhambra packages needed

| Package | POC decision | Reason |
|---|---|---|
| `alhambra_plugin_api` | Required | `AlhambraPlugin`, `PluginMetadata`, `PluginContext`, view and navigation contribution contracts |
| `alhambra_plugin_runtime` | Host-only required | `PluginManager` and compiled plugin activation |
| `alhambra_plugin_host` | Host-only required | Startup/shutdown lifecycle coordinator |
| `alhambra_ui` | Optional host choice | Use if the embedding application wants Alhambra's shell; the Tarsius view must also work in an ordinary Flutter host |
| `alhambra_charts_tenun` | Defer | Tarsius already owns a Tenun-backed `tarsius_ui`; avoid duplicate global chart registration until a focused compatibility test proves a consolidation path |
| `alhambra_sdk` | Defer for POC | Useful later for external extension authors; the first adapter can depend directly on the public plugin API |
| `alhambra_identity*` | Defer | Host supplies authenticated principal and authorized data port; Tarsius retains observability authorization semantics |
| `alhambra_data*` | Defer | Existing Tarsius persistence remains in place until a separate adapter/conformance decision |
| `alhambra_network*` | Defer | Existing provider SPI and transport implementations remain Tarsius-owned |

Do not depend on Alhambra's standalone application package.

## 3. Proposed Tarsius package boundaries

Add a small Flutter adapter package, provisionally `tarsius_alhambra`, with these responsibilities only:

- implement `AlhambraPlugin`;
- accept a host-created Tarsius dashboard/view factory and immutable plugin configuration;
- register stable, namespaced view/navigation IDs;
- translate Alhambra lifecycle into Tarsius widget/resource lifecycle;
- expose no provider credentials or backend implementation details through Alhambra UI contracts.

It may depend on `alhambra_plugin_api`, `tarsius_core`, and the existing dashboard/UI packages. It must not own telemetry querying, dashboard persistence, RBAC policy, alert evaluation or provider registration.

Keep `tarsius_embed` as the lightweight direct Flutter embedding API for hosts that do not use Alhambra. The Alhambra adapter should reuse its public dashboard/view composition where practical, not fork its isolated-state implementation.

## 4. Host-injected monitoring boundary

The host composition root remains responsible for authentication, tenant selection and authorization. Tarsius should receive an already-authorized query/catalog port rather than an identity SDK or raw backend credentials.

Proposed conceptual inputs to the adapter:

- stable host instance ID;
- immutable `TarsiusScope`;
- selected dashboard ID or dashboard definition;
- a Tarsius-owned authorized monitoring facade;
- optional lifecycle/diagnostic callback.

The adapter must not infer tenant membership from Alhambra navigation context, plugin capability declarations, workspace labels or route visibility. Those are composition/presentation metadata, not authorization.

For production, the monitoring facade should call a Tarsius API/BFF. Do not pass Prometheus, Loki or Tempo administrator tokens into Flutter clients.

## 5. Compatibility gate discovered during repository inspection

The current package SDK floors do not align:

- Tarsius Flutter packages inspected for this slice declare Dart `^3.12.2`.
- Alhambra `alhambra_plugin_api`, `alhambra_plugin_runtime` and `alhambra_plugin_host` currently declare Dart `^3.13.2`.

Therefore a direct dependency cannot be considered compatible until the Tarsius supported Dart/Flutter floor is deliberately raised to a version satisfying Alhambra, or Alhambra publishes compatible package constraints. Do not silently edit constraints to make pub resolution appear successful.

Before adding the dependency:
1. Confirm the actual Dart/Flutter SDK used by Tarsius CI and supported deployment targets.
2. Run `flutter pub get` against the selected Alhambra ref.
3. Run `dart analyze` and tests for the adapter and embedding packages.
4. Run a Flutter web build if web embedding remains supported.
5. Record the SDK floor change as an explicit compatibility decision.

The inspected Alhambra packages use local path dependencies within the Alhambra monorepo. Cross-repository consumption must be tested using the chosen Git/path/hosted distribution strategy; do not assume that a Git dependency on one nested package resolves its sibling packages for a downstream repository.

## 6. Tenun/chart integration policy

There are two current integration surfaces:
- Tarsius `tarsius_ui` directly depends on the Tenun and Tenun Core Git repositories.
- Alhambra `alhambra_charts_tenun` wraps Tenun as a compiled Alhambra plugin and documents a host-injected `TenunChartCatalog`.

For the first POC, use the existing Tarsius dashboard widgets. Do not register both chart registries or introduce Alhambra's chart browser as a second dashboard model.

A later chart consolidation decision must compare:
- chart definition schema and supported series/panel types;
- query execution and authorization boundary;
- global registry initialization and teardown semantics;
- dependency/version pinning and licensing;
- migration of existing Tarsius panel definitions.

## 7. Acceptance criteria

- [x] Tarsius adapter scaffold implements only public Alhambra plugin API contracts.
- [x] Adapter scaffold contributes one monitoring view and one navigation item.
- [ ] Compile and run the adapter against the pinned Alhambra revision.
- [x] Adapter contributes exactly one monitoring view and one navigation item.
- [ ] The view renders an existing Tarsius dashboard without duplicating dashboard/query logic.
- [ ] A plain Flutter host can still use `tarsius_embed` without importing Alhambra.
- [x] A host example and lifecycle test exercise activation/deactivation through `PluginHostLifecycle` (execution still awaits CI).
- [ ] Deactivation removes Tarsius-owned contributions and disposes adapter-owned subscriptions.
- [ ] Tenant/resource authorization remains in the Tarsius service/backend boundary.
- [ ] No telemetry credentials are embedded in Flutter client configuration.
- [ ] No Alhambra core package imports Tarsius.
- [ ] SDK compatibility, package resolution, analyzer, focused tests and web build are verified on a declared supported toolchain.

## 8. Out of scope for this milestone

- Replacing Tarsius domain/provider/dashboard/alert packages with Alhambra packages.
- Moving Tarsius backend or telemetry collection into Alhambra.
- Replacing the existing Tarsius Tenun chart implementation.
- Runtime download and execution of arbitrary Dart plugins.
- Multi-tenant backend, durable alert evaluation, hybrid agents or federation.
- Migrating Gamelan or Syirkah before the standalone proof-of-concept passes.

## 9. Implementation order

1. Resolve and document the Dart/Flutter compatibility floor (the adapter currently declares Alhambra's `^3.13.2` floor).
2. Verify cross-repository package consumption using the pinned Alhambra commit; in particular, validate Alhambra's internal sibling path dependencies resolve from the Git package source.
3. Run the package CI job: dependency resolution, formatting, analyzer and lifecycle tests.
4. Run the host example CI job and verify the Flutter web build.
5. Verify rendering, host-authorized data injection and teardown on a supported host.
6. Only then consider migrating the Tarsius console shell or downstream application embedding.
