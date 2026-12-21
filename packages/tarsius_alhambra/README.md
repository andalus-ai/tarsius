# Tarsius Alhambra adapter

A small compiled-plugin adapter that contributes the existing Tarsius embedded dashboard to an Alhambra host.

## Host composition

Import the adapter, embed configuration and Tarsius domain types used by the host:

```dart
import 'package:tarsius_alhambra/tarsius_alhambra.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_embed/tarsius_embed.dart';
```

The host owns plugin construction, startup/shutdown, authentication, authorization and the monitoring configuration. Register the plugin through the same compiled-plugin lifecycle used by the Alhambra Plugin Host Starter.

```dart
final monitoringPlugin = TarsiusMonitoringPlugin(
  config: TarsiusEmbedConfig(
    scope: const TarsiusScope(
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

This package currently requires Dart `^3.13.2` because the selected Alhambra plugin API declares that SDK floor. The dependency is pinned to Alhambra commit `8d503f6c70d42247e6cc20a00b551e8d4b8c07b2`. Review and update that pin deliberately when adopting a newer Alhambra API.

## Run the host example

The `example/` directory is a minimal Flutter host. It constructs a compiled plugin, starts it through `PluginHostLifecycle`, and renders the contributed view inside a host-owned `Scaffold`.

```sh
cd packages/tarsius_alhambra/example
flutter pub get
flutter run -d chrome
```

The example uses Tarsius' default provider configuration for demonstration. Replace it with host-authorized configuration in a real deployment; never embed long-lived observability credentials in the Flutter client.

The adapter package tests also exercise activation and shutdown through Alhambra's real `PluginHostLifecycle` and verify that the view, navigation item, and navigation group are removed on shutdown.