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


## Demo experience configuration

The demo profile accepts independent compile-time controls:

```bash
flutter run --dart-define=AOP_PROFILE=demo
flutter run --dart-define=AOP_PROFILE=demo --dart-define=AOP_DEMO_SCENARIO=degraded
flutter run --dart-define=AOP_PROFILE=demo --dart-define=AOP_DEMO_SCENARIO=incident --dart-define=AOP_DEMO_SEED=20261221 --dart-define=AOP_DEMO_HISTORY_MINUTES=60
```

- `AOP_DEMO_SCENARIO`: `balanced` (default), `degraded`, or `incident`.
- `AOP_DEMO_SEED`: deterministic fixture seed (default `42`).
- `AOP_DEMO_HISTORY_MINUTES`: generated history window in minutes (default `180`).

Unknown scenarios and non-positive history windows block startup with a visible
configuration error. Scenario controls do not select or enable the deployment
profile: `AOP_PROFILE=production` remains subject to production capability
validation and is never seeded with synthetic events.

The console owns the live `DemoEventFeed` through a Riverpod provider. It starts
only when the demo profile explicitly enables it and is stopped on provider
disposal. Initial history and live events use the same fixture configuration.
