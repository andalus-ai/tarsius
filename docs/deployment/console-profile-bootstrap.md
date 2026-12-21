# Console profile selection

The console selects a deployment profile independently of Flutter's build mode.

## Demo (default)

```sh
cd apps/console
flutter run --dart-define=TARSIUS_PROFILE=demo
```

Demo uses the existing local authentication, local preferences, and simulated
telemetry adapters. Demo fixtures are seeded only when the selected profile is
`demo`. Authentication remains enabled; the legacy `TARSIUS_AUTH_OFF=true`
development shortcut is rejected by profile validation.

## Production

```sh
cd apps/console
flutter run --dart-define=TARSIUS_PROFILE=production
```

The current console composition does not yet provide remote authentication,
remote persistent storage, gateway-routed telemetry, external secret
management, server-side authorization, or audit export. Therefore production
startup is intentionally blocked with a list of missing requirements.

This is expected behavior, not a production-ready mode. Do not bypass the
validation screen or label this console production-ready until the real
adapters are integrated and tested. Build mode (`--release`) does not change
the selected deployment profile.
