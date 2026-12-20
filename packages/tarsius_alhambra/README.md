# Tarsius Alhambra adapter

A small compiled-plugin adapter that contributes the existing Tarsius embedded dashboard to an Alhambra host.

## Host composition

Import the adapter and the Tarsius domain types used by the host configuration:

```dart
import 'package:tarsius_alhambra/tarsius_alhambra.dart';
import 'package:tarsius_core/tarsius_core.dart';
```


The host owns plugin construction, startup/shutdown, authentication, authorization and the monitoring configuration. Register the plugin through the same compiled-plugin lifecycle used by the Alhambra Plugin Host Starter.

```dart
final monitoringPlugin = TarsiusMonitoringPlugin(
  config: AopEmbedConfig(
    scope: const AopScope(
      organizationId: 'acme',
      applicationId: 'gamelan',
      environmentId: 'production',
    ),
    providers: authorizedProviderConfigs,
  ),
  dashboardId: 'service-overview',
  showToolbar: true,
);
```

Add `TarsiusMonitoringPlugin.pluginId` to the host's compiled plugin map and create the matching `DiscoveredPlugin` manifest. Activate it with `PluginHostLifecycle`; the adapter registers one view and one navigation entry.

## Boundaries

- Tarsius owns dashboards, panels, telemetry provider SPIs and alerting.
- Alhambra owns plugin activation and host navigation/view composition.
- The host supplies the authenticated scope and authorized provider/query configuration.
- Navigation visibility and plugin capability declarations are not authorization.
- Do not place long-lived Prometheus, Loki or Tempo credentials in a Flutter client. Production deployments should use a Tarsius API/BFF.

This adapter does not replace `tarsius_embed`; plain Flutter applications can continue using that package directly without depending on Alhambra.

## Compatibility

This package currently requires Dart `^3.13.2` because the selected Alhambra plugin API declares that SDK floor. It consumes Alhambra from its Git monorepo at `main` for this integration proof of concept. Pin a reviewed commit before publishing or adopting it in production.
