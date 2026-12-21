import 'package:tarsius_core/tarsius_core.dart';

import 'alert_rule.dart';

TarsiusScope _scope(String app, String env) => TarsiusScope(
    organizationId: 'default', applicationId: app, environmentId: env);

/// Starter rules that work against the simulated and operational-event providers.
List<AlertRule> defaultAlertRules() => [
      AlertRule(
        id: 'rule-service-down',
        name: 'Service down',
        description: 'A monitored service stopped reporting as up.',
        query: const QuerySpec(
          kind: SignalKind.metrics,
          expression:
              'up{application="{{application}}",environment="{{environment}}"}',
          window: Duration(minutes: 10),
        ),
        scope: _scope('gamelan', 'production'),
        comparator: AlertComparator.lt,
        threshold: .5,
        severity: AlertSeverity.critical,
      ),
      AlertRule(
        id: 'rule-workflow-failures',
        name: 'Workflow failure rate (production)',
        description: 'More than 9% of workflow executions are failing.',
        query: const QuerySpec(
          kind: SignalKind.metrics,
          providerId: 'ops-events',
          expression:
              'ratio(workflow.execution.completed{application={{application}},environment={{environment}},status=failed})',
          window: Duration(minutes: 30),
          step: Duration(minutes: 1),
        ),
        scope: _scope('gamelan', 'production'),
        comparator: AlertComparator.gt,
        threshold: .09,
        forEvaluations: 2,
        severity: AlertSeverity.warning,
      ),
      AlertRule(
        id: 'rule-workflow-failures-staging',
        name: 'Workflow failure rate (staging)',
        description: 'Staging failure ratio above 12%.',
        query: const QuerySpec(
          kind: SignalKind.metrics,
          providerId: 'ops-events',
          expression:
              'ratio(workflow.execution.completed{application={{application}},environment={{environment}},status=failed})',
          window: Duration(minutes: 30),
          step: Duration(minutes: 1),
        ),
        scope: _scope('gamelan', 'staging'),
        comparator: AlertComparator.gt,
        threshold: .12,
        severity: AlertSeverity.warning,
      ),
      AlertRule(
        id: 'rule-approval-sla',
        name: 'Approval SLA breaches',
        description: 'Too many approvals are exceeding the SLA.',
        query: const QuerySpec(
          kind: SignalKind.metrics,
          providerId: 'ops-events',
          expression:
              'ratio(project.approval.completed{application={{application}},environment={{environment}},slaBreached=true})',
          window: Duration(minutes: 30),
          step: Duration(minutes: 1),
        ),
        scope: _scope('syirkah', 'production'),
        comparator: AlertComparator.gt,
        threshold: .30,
        forEvaluations: 2,
        severity: AlertSeverity.critical,
      ),
    ];
