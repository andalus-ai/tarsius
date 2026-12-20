# Deployment profiles

Tarsius has two supported deployment intents: `demo` and `production`.
The profile policy lives in `tarsius_core`; the console, embedded SDK, and
future hosts compose concrete adapters and validate them against that policy.

## Demo

Use for local evaluation, screenshots, workshops, and repeatable demos.

- Keep authentication enabled (local first-run setup is supported).
- Use simulated telemetry; never point the demo seed feed at customer systems.
- Local persistence is acceptable.
- Data reset is enabled.
- Do not put real customer data or production credentials in demo fixtures.

## Production

Production is fail-closed. A host must provide all of the following before
starting with the production profile:

- Remote authentication backed by a server/BFF.
- Remote persistent storage; browser preferences are not the source of truth.
- Telemetry routed through an authenticated gateway, not directly to telemetry
  backends from a browser/mobile client.
- TLS for external connections.
- An external secret manager.
- Server-side authorization on every API/query/administrative operation.
- Exported audit records with an operational retention policy.
- Data reset disabled by default.

The policy validator reports all missing capabilities together. It does not
create infrastructure or claim that client-side authorization is sufficient.
Concrete adapters remain owned by their existing packages or by the host app.

## API

```dart
final policy = DeploymentProfilePolicy.forProfile(DeploymentProfile.production);
final errors = policy.validate(
  const DeploymentCapabilities(
    authentication: AuthenticationMode.remote,
    persistence: PersistenceMode.remote,
    telemetry: TelemetryMode.gateway,
    tlsEnabled: true,
    secretsManagedExternally: true,
    serverSideAuthorization: true,
    auditExportEnabled: true,
  ),
);
if (errors.isNotEmpty) {
  throw StateError('Invalid production deployment: ${errors.join('; ')}');
}
```

Do not infer production mode from `kReleaseMode`: build mode and deployment
profile are separate concerns. A release build may be a demo, and a production
deployment must not become safe merely because it was compiled in release mode.
