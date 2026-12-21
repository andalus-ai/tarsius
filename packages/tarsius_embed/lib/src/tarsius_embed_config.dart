import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';

/// Everything a host application supplies to embed TARSIUS. Keep one instance
/// alive (a `static final` or a field) - changing the instance rebuilds the
/// embedded state.
class TarsiusEmbedConfig {
  const TarsiusEmbedConfig({
    required this.scope,
    this.providers = defaultProviderConfigs,
    this.queryClient,
    this.extensions = const [],
    this.dashboards,
    this.eventStore,
    this.refreshInterval = const Duration(seconds: 30),
  });

  final TarsiusScope scope;

  /// Local providers used when [queryClient] is null. Retained for backwards
  /// compatibility with existing embedders.
  final List<ProviderConfig> providers;

  /// Optional host-authorized query client. When supplied, metrics, logs and
  /// traces use it exclusively; failures are surfaced and never fall back to
  /// direct local provider access. The server must authorize every request.
  final MonitoringQueryClient? queryClient;

  final List<MonitoringExtension> extensions;

  /// Dashboards available to the embed; defaults to the built-in templates.
  final List<DashboardDefinition>? dashboards;
  final Duration refreshInterval;

  /// Where the host application appends its operational events. Keep a
  /// reference to it; omit for an empty private store. Operational event
  /// queries remain local; the remote query client currently handles only
  /// metrics, logs and traces.
  final EventStore? eventStore;
}
