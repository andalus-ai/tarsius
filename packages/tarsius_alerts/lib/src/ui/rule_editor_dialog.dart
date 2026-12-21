import 'package:tarsius_alerting/tarsius_alerting.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/alert_rules_state.dart';

Future<void> showRuleEditor(
  BuildContext context,
  WidgetRef ref, {
  AlertRule? existing,
}) {
  final TarsiusScope scope =
      existing?.scope ?? ref.read<TarsiusScope>(scopeProvider);
  final registry = ref.read(providerRegistryProvider);
  final providerIds = [
    '@metrics',
    for (final p in registry.all)
      if (p.capabilities.contains(ProviderCapability.metrics)) p.config.id,
  ];

  final name = TextEditingController(text: existing?.name ?? '');
  final expression = TextEditingController(
    text: existing?.query.expression ?? '',
  );
  final threshold = TextEditingController(text: '${existing?.threshold ?? ''}');
  final evals = TextEditingController(text: '${existing?.forEvaluations ?? 1}');
  final app = TextEditingController(text: scope.applicationId);
  var env = environmentCatalog.contains(scope.environmentId)
      ? scope.environmentId
      : environmentCatalog.last;
  var target = providerIds.contains(existing?.query.target)
      ? existing!.query.target
      : providerIds.first;
  var comparator = existing?.comparator ?? AlertComparator.gt;
  var severity = existing?.severity ?? AlertSeverity.warning;
  String? error;

  return showDialog<void>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(existing == null ? 'New alert rule' : 'Edit alert rule'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                TextField(
                  controller: expression,
                  maxLines: 2,
                  style: const TextStyle(fontFamily: 'monospace'),
                  decoration: const InputDecoration(
                    labelText:
                        'Query ({{application}}, {{environment}} supported)',
                  ),
                ),
                DropdownButtonFormField<String>(
                  value: target,
                  decoration: const InputDecoration(labelText: 'Provider'),
                  items: [
                    for (final id in providerIds)
                      DropdownMenuItem(value: id, child: Text(id)),
                  ],
                  onChanged: (v) => setState(() => target = v ?? target),
                ),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<AlertComparator>(
                        value: comparator,
                        decoration: const InputDecoration(
                          labelText: 'When value',
                        ),
                        items: [
                          for (final c in AlertComparator.values)
                            DropdownMenuItem(value: c, child: Text(c.symbol)),
                        ],
                        onChanged: (v) =>
                            setState(() => comparator = v ?? comparator),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: threshold,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Threshold',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: evals,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'For N evaluations',
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: app,
                        decoration: const InputDecoration(
                          labelText: 'Application',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: env,
                        decoration: const InputDecoration(
                          labelText: 'Environment',
                        ),
                        items: [
                          for (final e in environmentCatalog)
                            DropdownMenuItem(value: e, child: Text(e)),
                        ],
                        onChanged: (v) => setState(() => env = v ?? env),
                      ),
                    ),
                  ],
                ),
                DropdownButtonFormField<AlertSeverity>(
                  value: severity,
                  decoration: const InputDecoration(labelText: 'Severity'),
                  items: [
                    for (final s in AlertSeverity.values)
                      DropdownMenuItem(value: s, child: Text(s.name)),
                  ],
                  onChanged: (v) => setState(() => severity = v ?? severity),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final t = double.tryParse(threshold.text.trim());
              final n = int.tryParse(evals.text.trim());
              if (name.text.trim().isEmpty ||
                  expression.text.trim().isEmpty ||
                  app.text.trim().isEmpty ||
                  t == null ||
                  n == null ||
                  n < 1) {
                setState(
                  () => error = 'Name, query, application, a numeric threshold and N ≥ 1 are required.',
                );
                return;
              }
              final ruleScope = TarsiusScope(
                organizationId: scope.organizationId,
                applicationId: app.text.trim(),
                environmentId: env,
              );
              if (!ref
                  .read(accessCheckerProvider)
                  .can(Permission.alertsManage, scope: ruleScope)) {
                setState(
                  () => error = 'You cannot manage alerts for $ruleScope.',
                );
                return;
              }
              final base =
                  existing?.query ??
                  const QuerySpec(
                    kind: SignalKind.metrics,
                    window: Duration(minutes: 30),
                    step: Duration(minutes: 1),
                  );
              ref
                  .read(alertRulesProvider.notifier)
                  .upsert(
                    AlertRule(
                      id:
                          existing?.id ??
                          'rule-${DateTime.now().millisecondsSinceEpoch}',
                      name: name.text.trim(),
                      description: existing?.description ?? '',
                      query: QuerySpec(
                        kind: SignalKind.metrics,
                        expression: expression.text.trim(),
                        providerId: target == '@metrics' ? null : target,
                        window: base.window,
                        step: base.step,
                      ),
                      scope: ruleScope,
                      comparator: comparator,
                      threshold: t,
                      forEvaluations: n,
                      severity: severity,
                      enabled: existing?.enabled ?? true,
                    ),
                  );
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}
