import 'package:tarsius_auth/tarsius_auth.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_editor/tarsius_editor.dart';
import 'package:tarsius_persistence/tarsius_persistence.dart';
import 'package:tarsius_providers/tarsius_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'bootstrap/deployment_blocked_app.dart';
import 'bootstrap/deployment_profile_config.dart';
import 'extensions/built_in_extensions.dart';
import 'persistence/secure_key_value_store.dart';

/// Development-only escape hatch. It is rejected by the demo profile policy
/// because even demos should exercise the authentication flow.
const _authOff = bool.fromEnvironment('AOP_AUTH_OFF');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final DeploymentProfileConfig profile;
  try {
    profile = DeploymentProfileConfig.fromEnvironment();
  } on FormatException catch (error) {
    runApp(
      DeploymentBlockedApp(
        profileName: 'unknown',
        issues: [error.toString()],
      ),
    );
    return;
  }

  // These describe the adapters actually wired below. Do not mark capabilities
  // as available merely because an environment variable requests production.
  const capabilities = DeploymentCapabilities(
    authentication: AuthenticationMode.local,
    persistence: PersistenceMode.local,
    telemetry: TelemetryMode.simulated,
  );
  final issues = profile.policy.validate(
    _authOff
        ? const DeploymentCapabilities(
            authentication: AuthenticationMode.disabled,
            persistence: PersistenceMode.local,
            telemetry: TelemetryMode.simulated,
          )
        : capabilities,
  );
  if (issues.isNotEmpty) {
    runApp(
      DeploymentBlockedApp(
        profileName: profile.profile.name,
        issues: issues,
      ),
    );
    return;
  }

  final prefs = await SharedPreferencesStore.create();
  final secrets = SecureKeyValueStore();
  final persistence = await AopPersistence.open(store: prefs, secrets: secrets);
  final store = InMemoryEventStore();

  // Demo fixtures are never seeded into a production runtime.
  if (profile.profile == DeploymentProfile.demo) {
    seedDemoEvents(store);
  }

  final AuthProvider auth = _authOff
      ? StaticAuthProvider.admin()
      : LocalAuthProvider(store: prefs, secrets: secrets);

  runApp(
    ProviderScope(
      overrides: [
        ...persistence.overrides,
        ...editorOverrides,
        ...authOverrides,
        tarsiusPersistenceProvider.overrideWithValue(persistence),
        authProviderProvider.overrideWithValue(auth),
        userDirectoryProvider.overrideWithValue(
          auth is UserDirectory ? auth as UserDirectory : null,
        ),
        auditStoreProvider.overrideWithValue(prefs),
        extensionsProvider.overrideWithValue(builtInExtensions),
        eventStoreProvider.overrideWithValue(store),
        panelExploreEnabledProvider.overrideWithValue(true),
      ],
      child: const ConsoleApp(),
    ),
  );
}
