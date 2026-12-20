import 'package:tarsius_core/tarsius_core.dart';

/// Operational monitoring for the Gamelan workflow engine.
class GamelanExtension implements MonitoringExtension {
  @override
  String get id => 'gamelan.ops';
  @override
  String get name => 'Gamelan Operations';
  @override
  String get applicationId => 'gamelan';

  static const _sel = 'application="gamelan",environment="{{environment}}"';

  @override
  List<DashboardDefinition> dashboards() => [
    DashboardDefinition(
      id: 'gamelan-workflows',
      name: 'Workflow execution',
      description: 'Workflow engine health, throughput and failures.',
      panels: [
        const PanelDefinition(
          id: 'success',
          title: 'Execution success rate',
          type: PanelType.gauge,
          colSpan: 3,
          height: 170,
          unit: 'percentunit',
          min: 0,
          max: 1,
          query: QuerySpec(
            kind: SignalKind.metrics,
            expression:
                'sum(rate(gamelan_workflow_executions_total{$_sel,status="success"}[5m])) / sum(rate(gamelan_workflow_executions_total{$_sel}[5m]))',
            window: Duration(minutes: 15),
          ),
        ),
        const PanelDefinition(
          id: 'failed',
          title: 'Failed executions / s',
          type: PanelType.stat,
          colSpan: 3,
          height: 170,
          unit: 'exec/s',
          warnAt: 3,
          errorAt: 6,
          query: QuerySpec(
            kind: SignalKind.metrics,
            expression:
                'sum(rate(gamelan_workflow_executions_total{$_sel,status="failed"}[5m]))',
            window: Duration(minutes: 15),
          ),
        ),
        const PanelDefinition(
          id: 'backlog',
          title: 'Queue backlog',
          type: PanelType.stat,
          colSpan: 3,
          height: 170,
          unit: 'jobs',
          query: QuerySpec(
            kind: SignalKind.metrics,
            expression: 'sum(gamelan_queue_depth{$_sel})',
            window: Duration(minutes: 15),
          ),
        ),
        const PanelDefinition(
          id: 'workers',
          title: 'Worker availability',
          type: PanelType.serviceStatus,
          colSpan: 3,
          height: 170,
          query: QuerySpec(
            kind: SignalKind.metrics,
            expression: 'up{$_sel}',
            window: Duration(minutes: 10),
          ),
        ),
        const PanelDefinition(
          id: 'by-status',
          title: 'Executions by status',
          type: PanelType.timeSeries,
          colSpan: 6,
          height: 280,
          unit: 'exec/s',
          query: QuerySpec(
            kind: SignalKind.metrics,
            expression:
                'sum by (status) (rate(gamelan_workflow_executions_total{$_sel}[5m]))',
          ),
        ),
        const PanelDefinition(
          id: 'duration',
          title: 'Workflow duration (p95)',
          type: PanelType.timeSeries,
          colSpan: 6,
          height: 280,
          unit: 's',
          query: QuerySpec(
            kind: SignalKind.metrics,
            expression:
                'histogram_quantile(0.95, sum by (le) (rate(gamelan_workflow_duration_seconds_bucket{$_sel}[5m])))',
          ),
        ),
        const PanelDefinition(
          id: 'engine-logs',
          title: 'Engine logs',
          type: PanelType.logStream,
          colSpan: 12,
          height: 280,
          query: QuerySpec(
            kind: SignalKind.logs,
            expression: '{application="gamelan"} |= "workflow"',
            window: Duration(minutes: 30),
            limit: 60,
          ),
        ),
      ],
    ),
    _kpi(),
  ];

  static const _ev = 'application=gamelan,environment={{environment}}';

  /// KPIs computed from workflow events emitted by Gamelan (provider: ops-events).
  DashboardDefinition _kpi() => const DashboardDefinition(
    id: 'gamelan-kpi',
    name: 'Operational KPIs',
    description: 'Business-level workflow KPIs from operational events.',
    panels: [
      PanelDefinition(
        id: 'k-completed',
        title: 'Completions (last 5 min)',
        type: PanelType.stat,
        colSpan: 3,
        height: 150,
        unit: 'exec',
        query: QuerySpec(
          kind: SignalKind.metrics,
          providerId: 'ops-events',
          expression: 'count(workflow.execution.completed{$_ev})',
          window: Duration(minutes: 30),
          step: Duration(minutes: 1),
        ),
      ),
      PanelDefinition(
        id: 'k-failure',
        title: 'Failure rate',
        type: PanelType.gauge,
        colSpan: 3,
        height: 150,
        unit: 'percentunit',
        min: 0,
        max: 1,
        warnAt: .05,
        errorAt: .15,
        query: QuerySpec(
          kind: SignalKind.metrics,
          providerId: 'ops-events',
          expression: 'ratio(workflow.execution.completed{$_ev,status=failed})',
          window: Duration(minutes: 30),
          step: Duration(minutes: 1),
        ),
      ),
      PanelDefinition(
        id: 'k-duration',
        title: 'Average duration',
        type: PanelType.stat,
        colSpan: 3,
        height: 150,
        unit: 'ms',
        query: QuerySpec(
          kind: SignalKind.metrics,
          providerId: 'ops-events',
          expression: 'avg(workflow.execution.completed{$_ev} @durationMs)',
          window: Duration(minutes: 30),
          step: Duration(minutes: 1),
        ),
      ),
      PanelDefinition(
        id: 'k-failed',
        title: 'Failed executions',
        type: PanelType.stat,
        colSpan: 3,
        height: 150,
        unit: 'exec',
        warnAt: 20,
        errorAt: 50,
        query: QuerySpec(
          kind: SignalKind.metrics,
          providerId: 'ops-events',
          expression: 'count(workflow.execution.completed{$_ev,status=failed})',
          window: Duration(minutes: 30),
          step: Duration(minutes: 1),
        ),
      ),
      PanelDefinition(
        id: 'k-by-status',
        title: 'Executions per second by status',
        type: PanelType.timeSeries,
        colSpan: 6,
        height: 280,
        unit: 'exec/s',
        query: QuerySpec(
          kind: SignalKind.metrics,
          providerId: 'ops-events',
          expression: 'rate(workflow.execution.completed{$_ev}) by status',
          window: Duration(hours: 1),
          step: Duration(minutes: 1),
        ),
      ),
      PanelDefinition(
        id: 'k-duration-wf',
        title: 'Average duration by workflow',
        type: PanelType.timeSeries,
        colSpan: 6,
        height: 280,
        unit: 'ms',
        query: QuerySpec(
          kind: SignalKind.metrics,
          providerId: 'ops-events',
          expression:
              'avg(workflow.execution.completed{$_ev} @durationMs) by workflow',
          window: Duration(hours: 1),
          step: Duration(minutes: 1),
        ),
      ),
      PanelDefinition(
        id: 'k-events',
        title: 'Recent workflow events',
        type: PanelType.eventStream,
        colSpan: 12,
        height: 300,
        query: QuerySpec(
          kind: SignalKind.events,
          expression: 'workflow.*',
          window: Duration(hours: 1),
          limit: 40,
        ),
      ),
    ],
  );
}
