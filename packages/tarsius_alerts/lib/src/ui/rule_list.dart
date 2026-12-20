import 'package:tarsius_alerting/tarsius_alerting.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/alert_rules_state.dart';
import '../state/alerts_state.dart';
import 'rule_editor_dialog.dart';
import 'severity_badge.dart';

class RuleList extends ConsumerWidget {
  const RuleList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(accessCheckerProvider);
    final rules = [
      for (final r in ref.watch(alertRulesProvider))
        if (access.can(Permission.alertsRead, scope: r.scope)) r,
    ];
    final statuses = ref.watch(alertsProvider.select((s) => s.statuses));
    final notifier = ref.read(alertRulesProvider.notifier);
    if (rules.isEmpty)
      return const EmptyView(
        message: 'No alert rules. Add one with the + button.',
      );
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      itemCount: rules.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final r = rules[i];
        final status = statuses[r.id];
        final manage = access.can(Permission.alertsManage, scope: r.scope);
        final health = !r.enabled
            ? const StatusBadge(label: 'disabled', tone: StatusTone.neutral)
            : status == null
            ? const StatusBadge(label: 'pending', tone: StatusTone.neutral)
            : status.error != null
            ? StatusBadge(
                label: 'error',
                tone: StatusTone.error,
                tooltip: status.error,
              )
            : status.firingSeries.isNotEmpty
            ? StatusBadge(
                label: 'firing ${status.firingSeries.length}',
                tone: StatusTone.error,
              )
            : const StatusBadge(label: 'ok', tone: StatusTone.ok);
        final latest = status?.samples.isEmpty ?? true
            ? ''
            : '\nlatest: ${status!.samples.take(3).map((s) => '${s.series}=${formatNumber(s.value)}').join(', ')}';
        return Card(
          child: ListTile(
            leading: Switch(
              value: r.enabled,
              onChanged: manage ? (v) => notifier.setEnabled(r.id, v) : null,
            ),
            title: Row(
              children: [
                Flexible(child: Text(r.name, overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 8),
                SeverityBadge(severity: r.severity),
              ],
            ),
            subtitle: Text(
              '${r.scope.applicationId}/${r.scope.environmentId} · value ${r.comparator.symbol} '
              '${formatNumber(r.threshold)} for ${r.forEvaluations} eval · ${r.query.target}\n'
              '${r.query.expression}$latest',
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
            isThreeLine: true,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                health,
                IconButton(
                  tooltip: 'Edit',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: manage
                      ? () => showRuleEditor(context, ref, existing: r)
                      : null,
                ),
                IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: manage ? () => notifier.remove(r.id) : null,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
