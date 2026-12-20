import 'package:tarsius_core/tarsius_core.dart';

/// Operational monitoring for Syirkah project delivery.
class SyirkahExtension implements MonitoringExtension {
  @override
  String get id => 'syirkah.ops';
  @override
  String get name => 'Syirkah Operations';
  @override
  String get applicationId => 'syirkah';

  static const _sel = 'application="syirkah",environment="{{environment}}"';

  @override
  List<DashboardDefinition> dashboards() => [
    DashboardDefinition(
      id: 'syirkah-delivery',
      name: 'Project delivery',
      description: 'Milestone progress, approvals and SLA compliance.',
      panels: [
        const PanelDefinition(
          id: 'progress',
          title: 'Milestone progress',
          type: PanelType.gauge,
          colSpan: 3,
          height: 170,
          unit: 'percentunit',
          min: 0,
          max: 1,
          query: QuerySpec(
            kind: SignalKind.metrics,
            expression: 'avg(syirkah_milestone_progress_ratio{$_sel})',
            window: Duration(minutes: 15),
          ),
        ),
        const PanelDefinition(
          id: 'pending',
          title: 'Pending approvals',
          type: PanelType.stat,
          colSpan: 3,
          height: 170,
          unit: 'items',
          query: QuerySpec(
            kind: SignalKind.metrics,
            expression: 'sum(syirkah_pending_approvals{$_sel})',
            window: Duration(minutes: 15),
          ),
        ),
        const PanelDefinition(
          id: 'sla',
          title: 'SLA compliance',
          type: PanelType.timeSeries,
          colSpan: 6,
          height: 170,
          unit: 'percentunit',
          min: 0,
          max: 1,
          query: QuerySpec(
            kind: SignalKind.metrics,
            expression:
                'avg by (project) (syirkah_sla_compliance_ratio{$_sel})',
          ),
        ),
        const PanelDefinition(
          id: 'tasks',
          title: 'Tasks completed / s',
          type: PanelType.timeSeries,
          colSpan: 12,
          height: 280,
          unit: 'tasks/s',
          query: QuerySpec(
            kind: SignalKind.metrics,
            expression:
                'sum by (project) (rate(syirkah_tasks_completed_total{$_sel}[5m]))',
          ),
        ),
      ],
    ),
    _kpi(),
  ];

  static const _ev = 'application=syirkah,environment={{environment}}';

  /// KPIs computed from project events emitted by Syirkah (provider: ops-events).
  DashboardDefinition _kpi() => const DashboardDefinition(
    id: 'syirkah-kpi',
    name: 'Operational KPIs',
    description: 'Task throughput and approval SLA from operational events.',
    panels: [
      PanelDefinition(
        id: 'k-tasks',
        title: 'Tasks completed (last 5 min)',
        type: PanelType.stat,
        colSpan: 3,
        height: 150,
        unit: 'tasks',
        query: QuerySpec(
          kind: SignalKind.metrics,
          providerId: 'ops-events',
          expression: 'count(project.task.completed{$_ev})',
          window: Duration(minutes: 30),
          step: Duration(minutes: 1),
        ),
      ),
      PanelDefinition(
        id: 'k-breach',
        title: 'Approval SLA breach rate',
        type: PanelType.gauge,
        colSpan: 3,
        height: 150,
        unit: 'percentunit',
        min: 0,
        max: 1,
        warnAt: .10,
        errorAt: .25,
        query: QuerySpec(
          kind: SignalKind.metrics,
          providerId: 'ops-events',
          expression:
              'ratio(project.approval.completed{$_ev,slaBreached=true})',
          window: Duration(minutes: 30),
          step: Duration(minutes: 1),
        ),
      ),
      PanelDefinition(
        id: 'k-approval-min',
        title: 'Average approval time',
        type: PanelType.stat,
        colSpan: 3,
        height: 150,
        unit: 'min',
        query: QuerySpec(
          kind: SignalKind.metrics,
          providerId: 'ops-events',
          expression: 'avg(project.approval.completed{$_ev} @durationMin)',
          window: Duration(minutes: 30),
          step: Duration(minutes: 1),
        ),
      ),
      PanelDefinition(
        id: 'k-approvals',
        title: 'Approvals completed',
        type: PanelType.stat,
        colSpan: 3,
        height: 150,
        unit: 'approvals',
        query: QuerySpec(
          kind: SignalKind.metrics,
          providerId: 'ops-events',
          expression: 'count(project.approval.completed{$_ev})',
          window: Duration(minutes: 30),
          step: Duration(minutes: 1),
        ),
      ),
      PanelDefinition(
        id: 'k-tasks-project',
        title: 'Tasks per second by project',
        type: PanelType.timeSeries,
        colSpan: 6,
        height: 280,
        unit: 'tasks/s',
        query: QuerySpec(
          kind: SignalKind.metrics,
          providerId: 'ops-events',
          expression: 'rate(project.task.completed{$_ev}) by project',
          window: Duration(hours: 1),
          step: Duration(minutes: 1),
        ),
      ),
      PanelDefinition(
        id: 'k-approval-project',
        title: 'Approval time by project',
        type: PanelType.timeSeries,
        colSpan: 6,
        height: 280,
        unit: 'min',
        query: QuerySpec(
          kind: SignalKind.metrics,
          providerId: 'ops-events',
          expression:
              'avg(project.approval.completed{$_ev} @durationMin) by project',
          window: Duration(hours: 1),
          step: Duration(minutes: 1),
        ),
      ),
      PanelDefinition(
        id: 'k-events',
        title: 'Recent project events',
        type: PanelType.eventStream,
        colSpan: 12,
        height: 300,
        query: QuerySpec(
          kind: SignalKind.events,
          expression: 'project.*',
          window: Duration(hours: 1),
          limit: 40,
        ),
      ),
    ],
  );
}
