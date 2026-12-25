# tarsius_dashboard

Flutter dashboard runtime for Tarsius: Riverpod dashboard state, panel
registration, query views, scope and refresh controls, and reusable dashboard
presets. Domain models and query contracts live in `tarsius_core`; provider
implementations live in `tarsius_providers`.

## Dashboard presets

`DashboardPresetCatalog` exposes reusable, provider-agnostic dashboard
blueprints:

- `service-health` — availability, request rate, latency and errors.
- `application-operations` — operational KPIs and recent workflow events.
- `workflow-execution` — throughput, failure ratio, duration and logs.
- `incident-investigation` — error signals, logs and traces.

Presets are definitions, not a separate dashboard persistence format. Copy one
into the host's editable dashboard collection with:

```dart
final dashboard =
    DashboardPresetCatalog.instantiate('workflow-execution');
ref.read(userDashboardsProvider.notifier).upsert(dashboard);
```

The catalog remains available in every deployment profile. It does not seed
synthetic data or depend on demo mode. The console provides a preview and
idempotent installation flow. Reinstalling an already installed preset returns
the existing dashboard unchanged, preserving user edits. Hosts should ensure
their configured providers support the selected signal kinds and metric names;
unsupported queries are reported by the normal panel query path.

## State and extension points

- Override `userDashboardsProvider` at the composition root to restore saved
  dashboards.
- Use `extensionsProvider` for application-specific, read-only dashboards.
- Override `panelBuildersProvider` to register additional panel types.
- Scope and refresh state are exposed as Riverpod providers.

## Tests

Run `flutter test` from this package directory.
