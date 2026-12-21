import 'dart:async';

import 'package:alhambra_plugin_api/alhambra_plugin_api.dart';
import 'package:alhambra_plugin_host/alhambra_plugin_host.dart';
import 'package:alhambra_plugin_runtime/alhambra_plugin_runtime.dart';
import 'package:flutter/material.dart';
import 'package:tarsius_alhambra/tarsius_alhambra.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_embed/tarsius_embed.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final manager = PluginManager();
  final plugin = TarsiusMonitoringPlugin(
    config: const TarsiusEmbedConfig(
      scope: TarsiusScope(
        organizationId: 'demo-org',
        applicationId: 'demo-app',
        environmentId: 'development',
      ),
    ),
    showToolbar: true,
  );
  final discovered = DiscoveredPlugin(
    manifest: const ExtensionManifest(
      id: TarsiusMonitoringPlugin.pluginId,
      name: 'Tarsius Monitoring',
      version: '0.1.0',
    ),
    directoryPath: 'compiled:tarsius-monitoring',
  );
  final lifecycle = PluginHostLifecycle(
    startupCoordinator: PluginStartupCoordinator(manager: manager),
    shutdownCoordinator: PluginShutdownCoordinator(manager: manager),
    discoveredPlugins: [discovered],
    compiledPlugins: {TarsiusMonitoringPlugin.pluginId: plugin},
  );

  final startup = await lifecycle.start();
  if (!startup.succeeded) {
    throw StateError('Tarsius plugin activation failed: ${startup.error}');
  }

  runApp(TarsiusMonitoringHost(manager: manager, lifecycle: lifecycle));
}

/// Minimal host composition: Alhambra owns activation and contribution
/// registries; the host chooses where the contributed view is rendered.
class TarsiusMonitoringHost extends StatefulWidget {
  const TarsiusMonitoringHost({
    required this.manager,
    required this.lifecycle,
    super.key,
  });

  final PluginManager manager;
  final PluginHostLifecycle lifecycle;

  @override
  State<TarsiusMonitoringHost> createState() => _TarsiusMonitoringHostState();
}

class _TarsiusMonitoringHostState extends State<TarsiusMonitoringHost> {
  @override
  void dispose() {
    unawaited(widget.lifecycle.shutdown());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.manager.runtime.views.get(
      TarsiusMonitoringPlugin.viewId,
    );
    final navigation = widget.manager.runtime.navigation.get(
      TarsiusMonitoringPlugin.navigationId,
    );

    if (view == null || navigation == null) {
      return const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text('Tarsius monitoring contribution unavailable'),
          ),
        ),
      );
    }

    return MaterialApp(
      title: 'Tarsius on Alhambra',
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      home: Scaffold(
        appBar: AppBar(
          title: Text(navigation.label),
          actions: const [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Center(child: Text('Alhambra host example')),
            ),
          ],
        ),
        body: Builder(builder: view.builder),
      ),
    );
  }
}
