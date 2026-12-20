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
import 'theme_mode_button.dart';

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

  /// Alerts carries a live count of active incidents.
  Widget _icon(WidgetRef ref, ConsoleSection s, {required bool selected}) {
    final icon = Icon(selected ? s.selectedIcon : s.icon);
    if (s != ConsoleSection.alerts) return icon;
    final count = ref.watch(alertCountsProvider).total;
    return Badge(isLabelVisible: count > 0, label: Text('$count'), child: icon);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(demoFeedProvider);
    ref.watch(persistenceBinderProvider);
    final access = ref.watch(accessCheckerProvider);
    final visible = ref.watch(visibleSectionsProvider);
    final active = ref.watch(activeSectionProvider);
    final notifier = ref.read(sectionProvider.notifier);

    // "Explore" on a panel jumps to the matching explorer.
    ref.listen<ExploreRequest?>(exploreRequestProvider, (_, request) {
      final target = switch (request?.spec.kind) {
        SignalKind.metrics => ConsoleSection.metrics,
        SignalKind.logs => ConsoleSection.logs,
        SignalKind.traces => ConsoleSection.traces,
        _ => null,
      };
      if (target != null) notifier.select(target);
    });

    final appBar = AppBar(
      title: const Text('Tarsius'),
      actions: [
        const ThemeModeButton(),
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
          message:
              'Your account has no permissions yet. Ask an administrator to assign a role.',
        ),
      );
    }

    final narrow = MediaQuery.sizeOf(context).width < 720;
    // Seven destinations don't fit a phone's bottom bar; use a drawer instead.
    final useDrawer = narrow && visible.length > 5;
    final useBar = narrow && !useDrawer && visible.length >= 2;
    final index = visible.indexOf(active);

    final body = Column(
      children: [
        if (active.usesScope) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Wrap(
              spacing: 16,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const ScopeSelector(),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (active == ConsoleSection.dashboards)
                      const TimeRangePicker(),
                    const RefreshControls(),
                  ],
                ),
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
      drawer: useDrawer
          ? NavigationDrawer(
              selectedIndex: index,
              onDestinationSelected: (i) {
                notifier.select(visible[i]);
                Navigator.of(context).pop();
              },
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 20, 16, 12),
                  child: Text(
                    'Tarsius',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                for (final s in visible)
                  NavigationDrawerDestination(
                    icon: _icon(ref, s, selected: false),
                    selectedIcon: _icon(ref, s, selected: true),
                    label: Text(s.label),
                  ),
              ],
            )
          : null,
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
                        icon: _icon(ref, s, selected: false),
                        selectedIcon: _icon(ref, s, selected: true),
                        label: Text(s.label),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            ),
      bottomNavigationBar: useBar
          ? NavigationBar(
              selectedIndex: index,
              onDestinationSelected: (i) => notifier.select(visible[i]),
              destinations: [
                for (final s in visible)
                  NavigationDestination(
                    icon: _icon(ref, s, selected: false),
                    selectedIcon: _icon(ref, s, selected: true),
                    label: s.label,
                  ),
              ],
            )
          : null,
    );
  }
}
