import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';

/// Everything a host application supplies to embed AOP. Keep one instance
/// alive (a `static final` or a field) - changing the instance rebuilds the
/// embedded state.
class AopEmbedConfig {
  const AopEmbedConfig({
    required this.scope,
    this.providers = defaultProviderConfigs,
    this.extensions = const [],
    this.dashboards,
    this.eventStore,
    this.refreshInterval = const Duration(seconds: 30),
  });

  final AopScope scope;
  final List<ProviderConfig> providers;
  final List<MonitoringExtension> extensions;

  /// Dashboards available to the embed; defaults to the built-in templates.
  final List<DashboardDefinition>? dashboards;
  final Duration refreshInterval;

  /// Where the host application appends its operational events. Keep a
  /// reference to it; omit for an empty private store.
  final EventStore? eventStore;
}
