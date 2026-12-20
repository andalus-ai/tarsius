import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/alerts_state.dart';
import 'incident_list.dart';
import 'rule_editor_dialog.dart';
import 'rule_list.dart';
import 'severity_badge.dart';

enum _Tab { incidents, rules }

class AlertsView extends ConsumerStatefulWidget {
  const AlertsView({super.key});

  @override
  ConsumerState<AlertsView> createState() => _AlertsViewState();
}

class _AlertsViewState extends ConsumerState<AlertsView> {
  _Tab _tab = _Tab.incidents;
  bool _showResolved = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(alertsProvider);
    final lastRun = state.lastRun;
    return Scaffold(
      floatingActionButton:
          _tab == _Tab.rules &&
              ref
                  .watch(accessCheckerProvider)
                  .canAnywhere(Permission.alertsManage)
          ? FloatingActionButton.extended(
              onPressed: () => showRuleEditor(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Add rule'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<_Tab>(
                  segments: const [
                    ButtonSegment(
                      value: _Tab.incidents,
                      label: Text('Incidents'),
                      icon: Icon(Icons.warning_amber),
                    ),
                    ButtonSegment(
                      value: _Tab.rules,
                      label: Text('Rules'),
                      icon: Icon(Icons.rule),
                    ),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (s) => setState(() => _tab = s.first),
                ),
                if (_tab == _Tab.incidents)
                  FilterChip(
                    label: const Text('Show resolved'),
                    selected: _showResolved,
                    onSelected: (v) => setState(() => _showResolved = v),
                  ),
                FilledButton.tonalIcon(
                  onPressed: state.evaluating
                      ? null
                      : () => ref.read(alertsProvider.notifier).evaluateNow(),
                  icon: state.evaluating
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.play_arrow),
                  label: const Text('Evaluate now'),
                ),
                if (lastRun != null)
                  Text(
                    'last run ${formatSpan(DateTime.now().difference(lastRun))} ago',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
              ],
            ),
          ),
          if (state.notificationErrors.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                'Notification failures: ${state.notificationErrors.join('; ')}',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          Expanded(
            child: _tab == _Tab.incidents
                ? IncidentList(showResolved: _showResolved)
                : const RuleList(),
          ),
        ],
      ),
    );
  }
}
