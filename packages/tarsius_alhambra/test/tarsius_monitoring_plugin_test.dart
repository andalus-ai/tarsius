import 'package:alhambra_plugin_api/alhambra_plugin_api.dart';
import 'package:alhambra_plugin_host/alhambra_plugin_host.dart';
import 'package:alhambra_plugin_runtime/alhambra_plugin_runtime.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarsius_alhambra/tarsius_alhambra.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_embed/tarsius_embed.dart';

void main() {
  group('TarsiusMonitoringPlugin', () {
    late TarsiusMonitoringPlugin plugin;

    setUp(() {
      plugin = TarsiusMonitoringPlugin(
        config: const TarsiusEmbedConfig(
          scope: TarsiusScope(
            organizationId: 'test-org',
            applicationId: 'test-app',
            environmentId: 'test',
          ),
        ),
      );
    });

    test('exposes stable Alhambra plugin metadata', () {
      expect(plugin.metadata.id, TarsiusMonitoringPlugin.pluginId);
      expect(plugin.metadata.name, 'Tarsius Monitoring');
      expect(plugin.metadata.version, '0.1.0');
    });

    test('keeps navigation contexts configurable', () {
      expect(
        plugin.navigationContexts,
        containsAll({
          NavigationContext.home,
          NavigationContext.admin,
          NavigationContext.workspace,
        }),
      );
    });

    test(
      'registers and removes contributions through host lifecycle',
      () async {
        final manager = PluginManager();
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
        expect(startup.succeeded, isTrue);
        expect(manager.activePlugins, hasLength(1));
        expect(
          manager.runtime.views.get(TarsiusMonitoringPlugin.viewId),
          isNotNull,
        );
        expect(
          manager.runtime.navigation.get(TarsiusMonitoringPlugin.navigationId),
          isNotNull,
        );
        expect(
          manager.runtime.navigation.getGroup(
            TarsiusMonitoringPlugin.navigationGroupId,
          ),
          isNotNull,
        );

        final shutdown = await lifecycle.shutdown();
        expect(shutdown.succeeded, isTrue);
        expect(shutdown.resourcesDisposed, isTrue);
        expect(manager.activePlugins, isEmpty);
        expect(
          manager.runtime.views.get(TarsiusMonitoringPlugin.viewId),
          isNull,
        );
        expect(
          manager.runtime.navigation.get(TarsiusMonitoringPlugin.navigationId),
          isNull,
        );
        expect(
          manager.runtime.navigation.getGroup(
            TarsiusMonitoringPlugin.navigationGroupId,
          ),
          isNull,
        );
      },
    );
  });
}
