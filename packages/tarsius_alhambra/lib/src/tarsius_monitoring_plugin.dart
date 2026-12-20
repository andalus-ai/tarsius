import 'package:alhambra_plugin_api/alhambra_plugin_api.dart';
import 'package:flutter/material.dart';
import 'package:tarsius_embed/tarsius_embed.dart';

/// Embeds an existing Tarsius dashboard as a compiled Alhambra plugin.
///
/// The host constructs this plugin and supplies an already-authorized
/// [AopEmbedConfig]. Authentication and authorization remain host/service
/// responsibilities; Alhambra navigation visibility is not an access grant.
final class TarsiusMonitoringPlugin implements AlhambraPlugin {
  TarsiusMonitoringPlugin({
    required this.config,
    this.dashboardId,
    this.showToolbar = false,
    this.navigationContexts = const {
      NavigationContext.home,
      NavigationContext.admin,
      NavigationContext.workspace,
    },
  });

  static const pluginId = 'andalus.tarsius.monitoring';
  static const viewId = 'andalus.tarsius.monitoring.overview';
  static const navigationGroupId = 'andalus.tarsius.monitoring';
  static const navigationId = 'andalus.tarsius.monitoring.open';

  /// Configuration supplied by the host. Provider credentials must be
  /// short-lived and scoped; production hosts should use a Tarsius API/BFF.
  final AopEmbedConfig config;
  final String? dashboardId;
  final bool showToolbar;
  final Set<NavigationContext> navigationContexts;

  @override
  PluginMetadata get metadata => const PluginMetadata(
        id: pluginId,
        name: 'Tarsius Monitoring',
        version: '0.1.0',
        description: 'Observability dashboards embedded in an Alhambra host.',
      );

  @override
  Future<void> activate(PluginContext context) async {
    context.ui.views.register(
      ViewContribution(
        id: viewId,
        ownerId: pluginId,
        title: 'Monitoring overview',
        icon: Icons.monitor_heart_outlined,
        builder: (_) => AopEmbeddedDashboard(
          config: config,
          dashboardId: dashboardId,
          showToolbar: showToolbar,
        ),
      ),
    );

    context.ui.navigation.registerGroup(
      const NavigationGroup(
        id: navigationGroupId,
        title: 'OBSERVABILITY',
        order: 70,
      ),
      ownerId: pluginId,
    );
    context.ui.navigation.register(
      NavigationContribution(
        id: navigationId,
        ownerId: pluginId,
        groupId: navigationGroupId,
        label: 'Monitoring',
        icon: Icons.monitor_heart_outlined,
        viewId: viewId,
        contexts: navigationContexts,
      ),
    );
  }

  @override
  Future<void> deactivate(PluginContext context) async {
    // Alhambra's PluginManager removes all contributions owned by pluginId
    // after this hook completes. No adapter-owned resources need disposal.
  }
}
