import 'package:tarsius_alerting/tarsius_alerting.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';
import 'package:test/test.dart';

class FakeMetrics implements TelemetryProvider, MetricsProvider {
  double value = 0;
  bool fail = false;
  @override
  final config = const ProviderConfig(
    id: 'fake',
    name: 'fake',
    type: ProviderType.simulated,
    baseUrl: '',
  );
  @override
  Set<ProviderCapability> get capabilities => {ProviderCapability.metrics};
  @override
  Future<ConnectionStatus> checkConnection() async =>
      ConnectionStatus(state: HealthState.up, checkedAt: DateTime.now());
  @override
  void close() {}
  @override
  Future<MetricsResult> queryMetrics(MetricsQuery q) async {
    if (fail) throw ProviderException('backend unreachable');
    return MetricsResult(
      series: [
        Series(name: 'svc', points: [DataPoint(DateTime.now(), value)]),
      ],
    );
  }
}

AlertRule rule({int forEvals = 1, bool enabled = true}) => AlertRule(
      id: 'r1',
      name: 'High',
      query: const QuerySpec(
        kind: SignalKind.metrics,
        providerId: 'fake',
        expression: 'x',
      ),
      scope: const TarsiusScope(
        organizationId: 'o',
        applicationId: 'a',
        environmentId: 'e',
      ),
      comparator: AlertComparator.gt,
      threshold: 10,
      forEvaluations: forEvals,
      enabled: enabled,
    );

void main() {
  late FakeMetrics fake;
  late ProviderRegistry registry;
  late List<IncidentEvent> delivered;
  late AlertEngine engine;

  setUp(() {
    fake = FakeMetrics();
    registry = ProviderRegistry([fake]);
    delivered = [];
    engine = AlertEngine(channels: [CallbackChannel('test', delivered.add)]);
  });

  test(
      'opens only after the breach lasts forEvaluations, then resolves on recovery',
      () async {
    fake.value = 50;
    await engine.evaluate([rule(forEvals: 2)], registry);
    expect(engine.incidents, isEmpty);

    final r = await engine.evaluate([rule(forEvals: 2)], registry);
    expect(r.events.single.type, IncidentEventType.opened);
    expect(engine.incidents.single.status, IncidentStatus.open);

    fake.value = 80;
    await engine.evaluate([rule(forEvals: 2)], registry);
    expect(engine.incidents.single.worstValue, 80);

    fake.value = 1;
    await engine.evaluate([rule(forEvals: 2)], registry);
    expect(engine.incidents.single.status, IncidentStatus.resolved);
    expect(engine.incidents.single.resolveReason, 'recovered');
    expect(delivered.map((e) => e.type), [
      IncidentEventType.opened,
      IncidentEventType.resolved,
    ]);
  });

  test('a single blip below forEvaluations never opens an incident', () async {
    fake.value = 50;
    await engine.evaluate([rule(forEvals: 3)], registry);
    fake.value = 1;
    await engine.evaluate([rule(forEvals: 3)], registry);
    fake.value = 50;
    await engine.evaluate([rule(forEvals: 3)], registry);
    expect(engine.incidents, isEmpty);
  });

  test('acknowledge moves open to acknowledged once', () async {
    fake.value = 50;
    await engine.evaluate([rule()], registry);
    final id = engine.incidents.single.id;
    expect(await engine.acknowledge(id), isTrue);
    expect(await engine.acknowledge(id), isFalse);
    expect(engine.incidents.single.status, IncidentStatus.acknowledged);
  });

  test('disabling a rule resolves its open incidents', () async {
    fake.value = 50;
    await engine.evaluate([rule()], registry);
    await engine.evaluate([rule(enabled: false)], registry);
    expect(engine.incidents.single.status, IncidentStatus.resolved);
    expect(engine.incidents.single.resolveReason, 'rule disabled or removed');
  });

  test('provider errors are reported and do not change incidents', () async {
    fake.value = 50;
    await engine.evaluate([rule()], registry);
    fake.fail = true;
    final r = await engine.evaluate([rule()], registry);
    expect(r.statuses['r1']!.error, contains('unreachable'));
    expect(engine.incidents.single.status, IncidentStatus.open);
  });

  test('channel failures are collected, not thrown', () async {
    final bad = AlertEngine(
      channels: [CallbackChannel('boom', (_) => throw StateError('x'))],
    );
    fake.value = 50;
    final r = await bad.evaluate([rule()], registry);
    expect(r.notificationErrors.single, startsWith('boom'));
  });
  test(
    'restored active incidents continue without duplicates, then resolve',
    () async {
      fake.value = 50;
      await engine.evaluate([rule()], registry);
      final saved = engine.incidents
          .map((i) => IncidentJson.fromJson(i.toJson()))
          .toList();

      final fresh = AlertEngine()..restore(saved);
      await fresh.evaluate([rule()], registry);
      expect(fresh.incidents.length, 1);
      expect(fresh.incidents.single.status, IncidentStatus.open);

      fake.value = 1;
      await fresh.evaluate([rule()], registry);
      expect(fresh.incidents.single.status, IncidentStatus.resolved);

      fake.value = 50;
      await fresh.evaluate([rule()], registry);
      expect(
        fresh.incidents.map((i) => i.id).toSet().length,
        2,
      ); // new id, no clash
    },
  );
  test(
    'rules outside the caller\'s access are skipped with an error',
    () async {
      fake.value = 50;
      final r = await engine.evaluate(
        [rule()],
        registry,
        access: const DenyAllAccess(),
      );
      expect(r.statuses['r1']!.error, startsWith('Access denied'));
      expect(engine.incidents, isEmpty);
    },
  );
}
