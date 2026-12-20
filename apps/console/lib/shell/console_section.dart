import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum ConsoleSection {
  dashboards('Dashboards', Icons.dashboard_outlined, Icons.dashboard),
  metrics('Metrics', Icons.show_chart, Icons.show_chart),
  logs('Logs', Icons.subject, Icons.subject),
  traces('Traces', Icons.account_tree_outlined, Icons.account_tree),
  alerts('Alerts', Icons.notifications_none, Icons.notifications),
  providers('Providers', Icons.hub_outlined, Icons.hub),
  admin(
    'Admin',
    Icons.admin_panel_settings_outlined,
    Icons.admin_panel_settings,
  );

  const ConsoleSection(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// Whether the section is worth showing to someone with this access.
  bool isVisible(AccessChecker a) => switch (this) {
    ConsoleSection.dashboards => a.canAnywhere(Permission.dashboardsRead),
    ConsoleSection.metrics =>
      a.canAnywhere(Permission.explore) &&
          a.canAnywhere(Permission.metricsQuery),
    ConsoleSection.logs =>
      a.canAnywhere(Permission.explore) && a.canAnywhere(Permission.logsQuery),
    ConsoleSection.traces =>
      a.canAnywhere(Permission.explore) &&
          a.canAnywhere(Permission.tracesQuery),
    ConsoleSection.alerts => a.canAnywhere(Permission.alertsRead),
    ConsoleSection.providers => a.canAnywhere(Permission.providersRead),
    ConsoleSection.admin =>
      a.canAnywhere(Permission.usersManage) ||
          a.canAnywhere(Permission.auditRead),
  };

  /// Sections that use the scope selector and refresh controls.
  bool get usesScope => index <= ConsoleSection.alerts.index;
}

class SectionNotifier extends Notifier<ConsoleSection> {
  @override
  ConsoleSection build() => ConsoleSection.dashboards;
  void select(ConsoleSection s) => state = s;
}

final sectionProvider = NotifierProvider<SectionNotifier, ConsoleSection>(
  SectionNotifier.new,
);

final visibleSectionsProvider = Provider<List<ConsoleSection>>((ref) {
  final access = ref.watch(accessCheckerProvider);
  return [
    for (final s in ConsoleSection.values)
      if (s.isVisible(access)) s,
  ];
});

/// The selected section, or the first visible one when the selection is no
/// longer permitted (e.g. after signing in as someone else). Null = no access.
final activeSectionProvider = Provider<ConsoleSection?>((ref) {
  final visible = ref.watch(visibleSectionsProvider);
  final selected = ref.watch(sectionProvider);
  if (visible.isEmpty) return null;
  return visible.contains(selected) ? selected : visible.first;
});
