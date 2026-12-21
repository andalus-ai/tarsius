import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_providers/tarsius_providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'tarsius_embed_config.dart';

/// Gives [child] a fully isolated TARSIUS state container so embedded monitoring
/// never shares providers, scope or refresh timers with the host application.
class TarsiusEmbeddedHost extends StatefulWidget {
  const TarsiusEmbeddedHost({
    super.key,
    required this.config,
    required this.child,
  });

  final TarsiusEmbedConfig config;
  final Widget child;

  @override
  State<TarsiusEmbeddedHost> createState() => _TarsiusEmbeddedHostState();
}

class _TarsiusEmbeddedHostState extends State<TarsiusEmbeddedHost> {
  late ProviderContainer _container = _create(widget.config);

  static ProviderContainer _create(TarsiusEmbedConfig c) => ProviderContainer(
    overrides: [
      providerConfigsProvider.overrideWith(
        () => ProviderConfigsNotifier(c.providers),
      ),
      monitoringQueryClientProvider.overrideWithValue(c.queryClient),
      scopeProvider.overrideWith(() => ScopeNotifier(c.scope)),
      refreshIntervalProvider.overrideWith(
        () => RefreshIntervalNotifier(c.refreshInterval),
      ),
      extensionsProvider.overrideWithValue(c.extensions),
      eventStoreProvider.overrideWithValue(
        c.eventStore ?? InMemoryEventStore(),
      ),
      userDashboardsProvider.overrideWith(
        () => UserDashboardsNotifier(c.dashboards),
      ),
    ],
  );

  @override
  void didUpdateWidget(TarsiusEmbeddedHost old) {
    super.didUpdateWidget(old);
    if (!identical(old.config, widget.config)) {
      final previous = _container;
      _container = _create(widget.config);
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  @override
  void dispose() {
    _container.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      UncontrolledProviderScope(container: _container, child: widget.child);
}
