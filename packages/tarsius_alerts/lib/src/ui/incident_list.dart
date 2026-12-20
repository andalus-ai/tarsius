import 'package:tarsius_alerting/tarsius_alerting.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/alerts_state.dart';
import 'severity_badge.dart';

class IncidentList extends ConsumerWidget {
  const IncidentList({super.key, required this.showResolved});
  final bool showResolved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(alertsProvider.select((s) => s.incidents));
    final access = ref.watch(accessCheckerProvider);
    final items = all
        .where(
          (i) =>
              (showResolved || i.isActive) &&
              access.can(Permission.alertsRead, scope: i.scope),
        )
        .toList();
    if (items.isEmpty) {
      return EmptyView(
        message: showResolved ? 'No incidents yet' : 'No active incidents',
      );
    }
    final now = DateTime.now();
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final inc = items[i];
        final (label, tone) = switch (inc.status) {
          IncidentStatus.open => ('open', StatusTone.error),
          IncidentStatus.acknowledged => ('acknowledged', StatusTone.warn),
          IncidentStatus.resolved => ('resolved', StatusTone.ok),
        };
        return Card(
          child: ListTile(
            leading: SeverityBadge(severity: inc.severity),
            title: Text('${inc.ruleName} · ${inc.series}'),
            subtitle: Text(
              '${inc.scope.applicationId}/${inc.scope.environmentId} · '
              'value ${formatNumber(inc.lastValue)} ${inc.comparator.symbol} ${formatNumber(inc.threshold)} · '
              'worst ${formatNumber(inc.worstValue)}\n'
              'opened ${formatClock(inc.openedAt)} · ${formatSpan(inc.duration(now))}'
              '${inc.resolveReason == null ? '' : ' · ${inc.resolveReason}'}',
            ),
            isThreeLine: true,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                StatusBadge(label: label, tone: tone),
                if (inc.status == IncidentStatus.open &&
                    access.can(Permission.incidentsManage, scope: inc.scope))
                  TextButton(
                    onPressed: () =>
                        ref.read(alertsProvider.notifier).acknowledge(inc.id),
                    child: const Text('Acknowledge'),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
