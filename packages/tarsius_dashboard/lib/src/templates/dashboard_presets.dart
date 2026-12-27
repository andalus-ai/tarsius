import 'package:tarsius_core/tarsius_core.dart';

/// A reusable, built-in dashboard blueprint.
///
/// Presets are ordinary [DashboardDefinition] values. Consumers can copy a
/// preset into their editable dashboard collection; the preset itself remains
/// immutable and is not coupled to the demo deployment profile.
class DashboardPreset {
  const DashboardPreset({
    required this.id,
    required this.title,
    required this.description,
    required this.dashboard,
    this.tags = const [],
    this.version = 1,
  });

  final String id;
  final String title;
  final String description;
  final DashboardDefinition dashboard;
  final List<String> tags;

  /// Increment when the catalog definition changes incompatibly or materially.
  final int version;
}

/// Stable catalog of dashboards suitable for console, embedded and host apps.
///
/// Queries are provider-agnostic where possible: metrics use the metrics signal
/// and logs/traces use their respective signal kinds. Operational KPI panels
/// use the shared `ops-events` query language exposed by OperationalEventsProvider.
class DashboardPresetCatalog {
  DashboardPresetCatalog._();

  static const List<DashboardPreset> all = [
    DashboardPreset(
      id: 'service-health',
      title: 'Service health',
      version: 2,
      description: 'Availability, request volume, latency and error signals.',
      tags: ['service', 'golden-signals'],
      dashboard: DashboardDefinition(
        id: 'preset-service-health',
        name: 'Service health',
        description: 'Availability, request volume, latency and error signals.',
        panels: [
          PanelDefinition(
            id: 'availability',
            title: 'Service availability',
            type: PanelType.serviceStatus,
            colSpan: 12,
            height: 110,
            query: QuerySpec(
              kind: SignalKind.metrics,
              expression:
                  'up{application="{{application}}",environment="{{environment}}"}',
              window: Duration(minutes: 10),
            ),
          ),
          PanelDefinition(
            id: 'request-rate',
            title: 'Request rate',
            type: PanelType.timeSeries,
            unit: 'req/s',
            query: QuerySpec(
              kind: SignalKind.metrics,
              expression:
                  'sum(rate(http_server_request_duration_seconds_count{application="{{application}}",environment="{{environment}}"}[5m]))',
            ),
          ),
          PanelDefinition(
            id: 'latency',
            title: 'p95 request latency',
            type: PanelType.timeSeries,
            unit: 's',
            query: QuerySpec(
              kind: SignalKind.metrics,
              expression:
                  'histogram_quantile(0.95, sum(rate(http_server_request_duration_seconds_bucket{application="{{application}}",environment="{{environment}}"}[5m])) by (le))',
            ),
          ),
          PanelDefinition(
            id: 'errors',
            title: 'Failed requests',
            type: PanelType.stat,
            unit: 'err/s',
            warnAt: 3,
            errorAt: 6,
            query: QuerySpec(
              kind: SignalKind.metrics,
              expression:
                  'sum(rate(http_server_errors_total{application="{{application}}",environment="{{environment}}"}[5m]))',
              window: Duration(minutes: 15),
            ),
          ),
        ],
      ),
    ),
    DashboardPreset(
      id: 'application-operations',
      title: 'Application operations',
      description: 'Operational KPIs and recent application events.',
      tags: ['application', 'operations', 'events'],
      dashboard: DashboardDefinition(
        id: 'preset-application-operations',
        name: 'Application operations',
        description: 'Operational KPIs and recent application events.',
        panels: [
          PanelDefinition(
            id: 'completed-workflows',
            title: 'Completed workflows',
            type: PanelType.stat,
            query: QuerySpec(
              kind: SignalKind.metrics,
              expression:
                  'count(workflow.execution.completed{application="{{application}}",environment="{{environment}}"})',
              window: Duration(minutes: 60),
            ),
          ),
          PanelDefinition(
            id: 'failed-workflows',
            title: 'Failed workflows',
            type: PanelType.stat,
            warnAt: 1,
            errorAt: 5,
            query: QuerySpec(
              kind: SignalKind.metrics,
              expression:
                  'count(workflow.execution.completed{application="{{application}}",environment="{{environment}}",status=failed})',
              window: Duration(minutes: 60),
            ),
          ),
          PanelDefinition(
            id: 'workflow-events',
            title: 'Recent operational events',
            type: PanelType.eventStream,
            colSpan: 12,
            height: 320,
            query: QuerySpec(
              kind: SignalKind.metrics,
              expression:
                  'workflow.execution.completed{application="{{application}}",environment="{{environment}}"}',
              window: Duration(minutes: 60),
              limit: 50,
            ),
          ),
        ],
      ),
    ),
    DashboardPreset(
      id: 'workflow-execution',
      title: 'Workflow execution',
      description: 'Workflow throughput, failures and execution duration.',
      tags: ['workflow', 'gamelan', 'operations'],
      dashboard: DashboardDefinition(
        id: 'preset-workflow-execution',
        name: 'Workflow execution',
        description: 'Workflow throughput, failures and execution duration.',
        panels: [
          PanelDefinition(
            id: 'workflow-throughput',
            title: 'Workflow completions',
            type: PanelType.timeSeries,
            query: QuerySpec(
              kind: SignalKind.metrics,
              expression:
                  'rate(workflow.execution.completed{application="{{application}}",environment="{{environment}}"})',
            ),
          ),
          PanelDefinition(
            id: 'workflow-failure-ratio',
            title: 'Workflow failure ratio',
            type: PanelType.timeSeries,
            unit: 'percentunit',
            min: 0,
            max: 1,
            query: QuerySpec(
              kind: SignalKind.metrics,
              expression:
                  'ratio(workflow.execution.completed{status=failed,application="{{application}}",environment="{{environment}}"})',
            ),
          ),
          PanelDefinition(
            id: 'workflow-duration',
            title: 'Average execution duration',
            type: PanelType.timeSeries,
            unit: 'ms',
            query: QuerySpec(
              kind: SignalKind.metrics,
              expression:
                  'avg(workflow.execution.completed{application="{{application}}",environment="{{environment}}"} @durationMs)',
            ),
          ),
          PanelDefinition(
            id: 'workflow-log-events',
            title: 'Workflow logs',
            type: PanelType.logStream,
            colSpan: 12,
            height: 300,
            query: QuerySpec(
              kind: SignalKind.logs,
              expression:
                  '{application="{{application}}",environment="{{environment}}"}',
              window: Duration(minutes: 30),
              limit: 50,
            ),
          ),
        ],
      ),
    ),
    DashboardPreset(
      id: 'incident-investigation',
      title: 'Incident investigation',
      description: 'Correlate service errors with logs and distributed traces.',
      tags: ['incident', 'troubleshooting', 'logs', 'traces'],
      dashboard: DashboardDefinition(
        id: 'preset-incident-investigation',
        name: 'Incident investigation',
        description:
            'Correlate service errors with logs and distributed traces.',
        panels: [
          PanelDefinition(
            id: 'error-rate',
            title: 'Error rate',
            type: PanelType.timeSeries,
            unit: 'err/s',
            query: QuerySpec(
              kind: SignalKind.metrics,
              expression:
                  'sum(rate(http_server_errors_total{application="{{application}}",environment="{{environment}}"}[5m]))',
            ),
          ),
          PanelDefinition(
            id: 'incident-logs',
            title: 'Relevant logs',
            type: PanelType.logStream,
            colSpan: 12,
            height: 320,
            query: QuerySpec(
              kind: SignalKind.logs,
              expression:
                  '{application="{{application}}",environment="{{environment}}"}',
              window: Duration(minutes: 30),
              limit: 100,
            ),
          ),
          PanelDefinition(
            id: 'incident-traces',
            title: 'Recent traces',
            type: PanelType.traceList,
            colSpan: 12,
            height: 320,
            query: QuerySpec(
              kind: SignalKind.traces,
              expression: '',
              window: Duration(minutes: 30),
              limit: 50,
            ),
          ),
        ],
      ),
    ),
  ];

  static DashboardPreset? byId(String id) {
    for (final preset in all) {
      if (preset.id == id) return preset;
    }
    return null;
  }

  /// Returns a fresh dashboard value so callers can safely rename or edit it.
  static DashboardDefinition instantiate(String id) {
    final preset = byId(id);
    if (preset == null) {
      throw ArgumentError.value(id, 'id', 'Unknown dashboard preset');
    }
    final source = preset.dashboard;
    return DashboardDefinition(
      id: source.id,
      name: source.name,
      description: source.description,
      panels: source.panels
          .map((panel) => panel.copyWith())
          .toList(growable: true),
      presetId: preset.id,
      presetVersion: preset.version,
      presetBaselinePanels: source.panels
          .map((panel) => panel.copyWith())
          .toList(growable: false),
    );
  }
}
