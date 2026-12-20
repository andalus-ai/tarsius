import 'package:tarsius_alerts/tarsius_alerts.dart';
import 'package:tarsius_auth/tarsius_auth.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_persistence/tarsius_persistence.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/admin/admin_section.dart';
import '../features/dashboards/dashboards_page.dart';
import '../features/demo/demo_feed.dart';
import '../features/explorer/logs_explorer_page.dart';
import '../features/explorer/metrics_explorer_page.dart';
import '../features/explorer/traces_explorer_page.dart';
import '../features/providers/providers_page.dart';
import '../features/startup/issues_banner.dart';
import '../features/startup/reset_data.dart';
import 'console_section.dart';

class ConsoleShell extends ConsumerWidget {
  const ConsoleShell({super.key});

  Widget _page(ConsoleSection s) => switch (s) {
    ConsoleSection.dashboards => const DashboardsPage(),
    ConsoleSection.metrics => const MetricsExplorerPage(),
    ConsoleSection.logs => const LogsExplorerPage(),
    ConsoleSection.traces => const TracesExplorerPage(),
    ConsoleSection.alerts => const AlertsView(),
    ConsoleSection.providers => const ProvidersPage(),
    ConsoleSection.admin => const AdminSection(),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(demoFeedProvider);
    ref.watch(persistenceBinderProvider);
    final access = ref.watch(accessCheckerProvider);
    final visible = ref.watch(visibleSectionsProvider);
    final active = ref.watch(activeSectionProvider);
    final notifier = ref.read(sectionProvider.notifier);

    final appBar = AppBar(
      title: const Text('Andalus Observability'),
      actions: [
        if (access.canAnywhere(Permission.alertsRead))
          AlertSummaryBadge(
            onTap: () => notifier.select(ConsoleSection.alerts),
          ),
        UserMenu(
          extraItems: [
            if (access.canAnywhere(Permission.dataReset))
              const PopupMenuItem(
                value: 'reset',
                child: Text('Reset saved data…'),
              ),
          ],
          onExtra: (v) {
            if (v == 'reset') confirmAndResetSavedData(context, ref);
          },
        ),
      ],
    );

    if (active == null) {
      return Scaffold(
        appBar: appBar,
        body: const EmptyView(
          message: 'Your account has no permissions yet. Ask an administrator to assign a role.',
        ),
      );
    }

    final narrow = MediaQuery.sizeOf(context).width < 720;
    final index = visible.indexOf(active);
    final body = Column(
      children: [
        if (active.usesScope) ...[
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Expanded(child: ScopeSelector()),
                RefreshControls(),
              ],
            ),
          ),
          const Divider(height: 1),
        ],
        const IssuesBanner(),
        Expanded(child: _page(active)),
      ],
    );

    return Scaffold(
      appBar: appBar,
      body: narrow
          ? body
          : Row(
              children: [
                NavigationRail(
                  selectedIndex: index,
                  labelType: NavigationRailLabelType.all,
                  onDestinationSelected: (i) => notifier.select(visible[i]),
                  destinations: [
                    for (final s in visible)
                      NavigationRailDestination(
                        icon: Icon(s.icon),
                        selectedIcon: Icon(s.selectedIcon),
                        label: Text(s.label),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            ),
      bottomNavigationBar: narrow && visible.length >= 2
          ? NavigationBar(
              selectedIndex: index,
              onDestinationSelected: (i) => notifier.select(visible[i]),
              destinations: [
                for (final s in visible)
                  NavigationDestination(
                    icon: Icon(s.icon),
                    selectedIcon: Icon(s.selectedIcon),
                    label: s.label,
                  ),
              ],
            )
          : null,
    );
  }
}
