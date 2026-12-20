import 'package:tarsius_core/tarsius_core.dart';

const _app = 'application="{{application}}",environment="{{environment}}"';

List<DashboardDefinition> defaultDashboards() => [
  DashboardDefinition(
    id: 'service-overview',
    name: 'Service overview',
    description: 'Golden signals for the selected application and environment.',
    panels: [
      const PanelDefinition(
        id: 'rps',
        title: 'Request rate',
        type: PanelType.stat,
        colSpan: 3,
        height: 150,
        unit: 'req/s',
        query: QuerySpec(
          kind: SignalKind.metrics,
          expression:
              'sum(rate(http_server_request_duration_seconds_count{$_app}[5m]))',
          window: Duration(minutes: 15),
        ),
      ),
      const PanelDefinition(
        id: 'p95',
        title: 'p95 latency',
        type: PanelType.stat,
        colSpan: 3,
        height: 150,
        unit: 's',
        query: QuerySpec(
          kind: SignalKind.metrics,
          expression:
              'histogram_quantile(0.95, sum(rate(http_server_request_duration_seconds_bucket{$_app}[5m])) by (le))',
          window: Duration(minutes: 15),
        ),
      ),
      const PanelDefinition(
        id: 'errors',
        title: 'Failed requests',
        type: PanelType.stat,
        colSpan: 3,
        height: 150,
        unit: 'err/s',
        warnAt: 3,
        errorAt: 6,
        query: QuerySpec(
          kind: SignalKind.metrics,
          expression: 'sum(rate(http_server_errors_total{$_app}[5m]))',
          window: Duration(minutes: 15),
        ),
      ),
      const PanelDefinition(
        id: 'cpu',
        title: 'CPU utilisation',
        type: PanelType.gauge,
        colSpan: 3,
        height: 150,
        unit: 'percentunit',
        min: 0,
        max: 1,
        warnAt: .7,
        errorAt: .9,
        query: QuerySpec(
          kind: SignalKind.metrics,
          expression: 'avg(rate(process_cpu_seconds_total{$_app}[5m]))',
          window: Duration(minutes: 15),
        ),
      ),
      const PanelDefinition(
        id: 'status',
        title: 'Service availability',
        type: PanelType.serviceStatus,
        colSpan: 12,
        height: 110,
        query: QuerySpec(
          kind: SignalKind.metrics,
          expression: 'up{$_app}',
          window: Duration(minutes: 10),
        ),
      ),
      const PanelDefinition(
        id: 'rps-series',
        title: 'Requests per second',
        type: PanelType.timeSeries,
        colSpan: 6,
        height: 280,
        unit: 'req/s',
        query: QuerySpec(
          kind: SignalKind.metrics,
          expression:
              'sum by (instance) (rate(http_server_request_duration_seconds_count{$_app}[5m]))',
        ),
      ),
      const PanelDefinition(
        id: 'latency-series',
        title: 'Request latency',
        type: PanelType.timeSeries,
        colSpan: 6,
        height: 280,
        unit: 's',
        query: QuerySpec(
          kind: SignalKind.metrics,
          expression:
              'histogram_quantile(0.95, sum by (le, instance) (rate(http_server_request_duration_seconds_bucket{$_app}[5m])))',
        ),
      ),
      const PanelDefinition(
        id: 'logs',
        title: 'Recent logs',
        type: PanelType.logStream,
        colSpan: 6,
        height: 320,
        query: QuerySpec(
          kind: SignalKind.logs,
          expression: '{application="{{application}}"}',
          window: Duration(minutes: 30),
          limit: 60,
        ),
      ),
      const PanelDefinition(
        id: 'traces',
        title: 'Recent traces',
        type: PanelType.traceList,
        colSpan: 6,
        height: 320,
        query: QuerySpec(
          kind: SignalKind.traces,
          expression: '',
          window: Duration(minutes: 30),
          limit: 15,
        ),
      ),
    ],
  ),
];
