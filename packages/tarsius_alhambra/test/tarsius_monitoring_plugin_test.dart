import 'package:alhambra_plugin_api/alhambra_plugin_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarsius_alhambra/tarsius_alhambra.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_embed/tarsius_embed.dart';

void main() {
  group('TarsiusMonitoringPlugin', () {
    late TarsiusMonitoringPlugin plugin;

    setUp(() {
      plugin = TarsiusMonitoringPlugin(
        config: const AopEmbedConfig(
          scope: AopScope(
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
  });
}
