import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';
import 'package:test/test.dart';

OperationalEvent ev(DateTime t, String status, {int ms = 100}) =>
    OperationalEvent(
      id: '${t.microsecondsSinceEpoch}$status',
      type: 'workflow.execution.completed',
      applicationId: 'gamelan',
      environmentId: 'production',
      occurredAt: t,
      attributes: {'status': status, 'durationMs': ms},
    );

void main() {
  final now = DateTime(2026, 12, 20, 12);
  final range = TimeRange(
    from: now.subtract(const Duration(minutes: 10)),
    to: now,
  );
  const step = Duration(minutes: 1);

  test('parser reads function, scope, matchers, attribute and group', () {
    final q = EventQuery.parse(
      'avg(workflow.execution.completed{application=gamelan,status="success"} @durationMs) by workflow',
    );
    expect(q.fn, EventFn.avg);
    expect(q.application, 'gamelan');
    expect(q.matchers, {'status': 'success'});
    expect(q.valueAttr, 'durationMs');
    expect(q.groupBy, 'workflow');
    expect(
      () => EventQuery.parse('nonsense'),
      throwsA(isA<ProviderException>()),
    );
  });

  test('ratio divides matching by all events of the type', () async {
    final store = InMemoryEventStore()
      ..addAll([
        for (var i = 0; i < 8; i++)
          ev(now.subtract(Duration(seconds: 10 + i)), 'success'),
        for (var i = 0; i < 2; i++)
          ev(now.subtract(Duration(seconds: 30 + i)), 'failed'),
      ]);
    final provider = OperationalEventsProvider(
      const ProviderConfig(
        id: 'e',
        name: 'e',
        type: ProviderType.events,
        baseUrl: '',
      ),
      store,
    );
    final r = await provider.queryMetrics(
      MetricsQuery(
        expression: 'ratio(workflow.execution.completed{application=gamelan,status=failed})',
        range: range,
        step: step,
      ),
    );
    expect(r.series.single.latest, closeTo(.2, 1e-9));
  });

  test('count with no events is a zero series, not empty', () async {
    final provider = OperationalEventsProvider(
      const ProviderConfig(
        id: 'e',
        name: 'e',
        type: ProviderType.events,
        baseUrl: '',
      ),
      InMemoryEventStore(),
    );
    final r = await provider.queryMetrics(
      MetricsQuery(expression: 'count(x.y)', range: range, step: step),
    );
    expect(r.series.single.latest, 0);
  });

  test('events provider is never resolved through @metrics', () {
    final reg = ProviderRegistry([
      OperationalEventsProvider(
        const ProviderConfig(
          id: 'e',
          name: 'e',
          type: ProviderType.events,
          baseUrl: '',
        ),
        InMemoryEventStore(),
      ),
    ]);
    expect(
      () => reg.require<MetricsProvider>('@metrics'),
      throwsA(isA<ProviderException>()),
    );
    expect(reg.require<MetricsProvider>('e'), isA<MetricsProvider>());
  });
}
