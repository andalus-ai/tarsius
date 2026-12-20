import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'event_state.dart';
import 'refresh_state.dart';

const simulatedProviderConfig = ProviderConfig(
  id: 'sim',
  name: 'Simulated telemetry',
  type: ProviderType.simulated,
  baseUrl: '',
);

const operationalEventsProviderConfig = ProviderConfig(
  id: 'ops-events',
  name: 'Operational events',
  type: ProviderType.events,
  baseUrl: '',
);

const defaultProviderConfigs = [
  simulatedProviderConfig,
  operationalEventsProviderConfig,
];

class ProviderConfigsNotifier extends Notifier<List<ProviderConfig>> {
  ProviderConfigsNotifier([List<ProviderConfig>? initial])
    : _initial = initial ?? defaultProviderConfigs;
  final List<ProviderConfig> _initial;

  @override
  List<ProviderConfig> build() => _initial;

  void upsert(ProviderConfig config) {
    final i = state.indexWhere((c) => c.id == config.id);
    state = i < 0 ? [...state, config] : ([...state]..[i] = config);
  }

  void remove(String id) => state = state.where((c) => c.id != id).toList();

  /// First provider for a signal is the primary one used by `@metrics` etc.
  void makePrimary(String id) {
    final target = state.firstWhere((c) => c.id == id);
    state = [target, ...state.where((c) => c.id != id)];
  }
}

/// Optional host-supplied query client. When present, metrics, logs and
/// traces queries use this client instead of constructing direct providers.
/// Authorization remains the responsibility of the remote server.
final monitoringQueryClientProvider = Provider<MonitoringQueryClient?>(
  (ref) => null,
);

final providerConfigsProvider =
    NotifierProvider<ProviderConfigsNotifier, List<ProviderConfig>>(
      ProviderConfigsNotifier.new,
    );

final providerRegistryProvider = Provider<ProviderRegistry>((ref) {
  final configs = ref.watch(providerConfigsProvider);
  final store = ref.watch(eventStoreProvider);
  final registry = ProviderRegistry(
    configs.map((c) => createProvider(c, eventStore: store)).toList(),
  );
  ref.onDispose(registry.closeAll);
  return registry;
});

final providerHealthProvider = FutureProvider.autoDispose
    .family<ConnectionStatus, String>((ref, id) async {
      ref.watch(refreshTickProvider);
      final provider = ref.watch(providerRegistryProvider).find(id);
      if (provider == null) {
        return ConnectionStatus(
          state: HealthState.unknown,
          checkedAt: DateTime.now(),
        );
      }
      return provider.checkConnection();
    });
