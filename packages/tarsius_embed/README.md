# tarsius_embed

Embed a complete Tarsius monitoring dashboard inside an existing Flutter
application. The package owns an isolated Riverpod container so its scope,
providers and refresh lifecycle do not leak into the host application.

## Query modes

### Local mode (backwards compatible)

Omit `queryClient` and provide local provider configurations as before:

```dart
TarsiusEmbedConfig(
  scope: const TarsiusScope(
    organizationId: 'org-1',
    applicationId: 'checkout',
    environmentId: 'production',
  ),
  providers: myLocalProviderConfigs,
)
```

### Remote mode

Pass a host-authorized implementation of `MonitoringQueryClient`:

```dart
TarsiusEmbedConfig(
  scope: const TarsiusScope(
    organizationId: 'org-1',
    applicationId: 'checkout',
    environmentId: 'production',
  ),
  queryClient: authenticatedTarsiusQueryClient,
)
```

When supplied, the query client handles metrics, logs and traces. It receives
the requested scope, typed query and optional explicit provider ID. A null
provider ID means the server should select its configured primary provider.

Remote failures are surfaced; Tarsius does not silently retry through local
provider URLs. This prevents a denied or unavailable remote request from
bypassing the host's intended security boundary.

Operational event queries remain local through the configured `EventStore`.
The current remote client SPI does not yet proxy event queries.

The host owns the query client's authentication/session lifecycle. Never put
Prometheus, Loki or Tempo credentials in a Flutter client. The remote server
must independently authenticate and authorize every scope and provider
selection; client-side permission checks are not a security boundary.

## Render the dashboard

```dart
SizedBox(
  height: 640,
  child: TarsiusEmbeddedDashboard(
    config: embedConfig,
    showToolbar: true,
  ),
)
```

Keep the `TarsiusEmbedConfig` instance stable. Replacing it recreates the isolated
dashboard state container.

## Hybrid deployments

Use the remote query client when a trusted central Tarsius gateway is
available. For disconnected or fully self-hosted deployments, configure local
providers explicitly. A deliberate hybrid routing/failover policy is not
implemented yet; do not emulate one by silently falling back from remote to
direct provider access.
