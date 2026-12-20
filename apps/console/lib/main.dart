import 'package:tarsius_auth/tarsius_auth.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_editor/tarsius_editor.dart';
import 'package:tarsius_persistence/tarsius_persistence.dart';
import 'package:tarsius_providers/tarsius_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'extensions/built_in_extensions.dart';
import 'persistence/secure_key_value_store.dart';

/// Development only: `flutter run --dart-define=AOP_AUTH_OFF=true` skips sign-in
/// and runs as an administrator. Never ship a build with this flag.
const _authOff = bool.fromEnvironment('AOP_AUTH_OFF');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferencesStore.create();
  final secrets = SecureKeyValueStore();
  final persistence = await AopPersistence.open(store: prefs, secrets: secrets);
  final store = InMemoryEventStore();
  seedDemoEvents(store);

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
