import 'package:test/test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';

void main() {
  group('DemoSeedConfig', () {
    test('default config preserves the existing demo dimensions', () {
      const config = DemoSeedConfig();
      expect(config.history, const Duration(hours: 3));
      expect(config.step, const Duration(seconds: 2));
      expect(config.environments, ['production', 'staging']);
      expect(config.scenario, DemoScenario.balanced);
    });

    test('rejects invalid fixture dimensions', () {
      expect(
        () => seedDemoFixtures(
          InMemoryEventStore(),
          config: const DemoSeedConfig(step: Duration.zero),
        ),
        throwsArgumentError,
      );
      expect(
        () => seedDemoFixtures(
          InMemoryEventStore(),
          config: const DemoSeedConfig(environments: []),
        ),
        throwsArgumentError,
      );
    });
  });

  group('seedDemoFixtures', () {
    test('produces repeatable event identities and payloads', () async {
      final now = DateTime.utc(2026, 12, 21, 12);
      final first = InMemoryEventStore();
      final second = InMemoryEventStore();

      seedDemoFixtures(first, now: now);
      seedDemoFixtures(second, now: now);

      final a = await first.query(const EventFilter());
      final b = await second.query(const EventFilter());
      expect(a, isNotEmpty);
      expect(a.map((event) => event.toJson()).toList(),
          b.map((event) => event.toJson()).toList());
    });

    test('supports a smaller custom fixture and scenario metadata', () async {
      final store = InMemoryEventStore();
      seedDemoFixtures(
        store,
        now: DateTime.utc(2026, 12, 21, 12),
        config: const DemoSeedConfig(
          history: Duration(seconds: 4),
          step: Duration(seconds: 2),
          environments: ['preview'],
          workflows: ['checkout'],
          projects: ['demo-project'],
          scenario: DemoScenario.incident,
        ),
      );

      final events = await store.query(const EventFilter());
      expect(events, isNotEmpty);
      expect(events.every((event) => event.environmentId == 'preview'), isTrue);
      expect(
        events.every((event) => event.attributes['demoScenario'] == 'incident'),
        isTrue,
      );
      expect(events.every((event) => event.applicationId == 'gamelan' ||
          event.applicationId == 'syirkah'), isTrue);
    });

    test('legacy seed entry point remains deterministic', () async {
      final now = DateTime.utc(2026, 12, 21, 12);
      final a = InMemoryEventStore();
      final b = InMemoryEventStore();
      seedDemoEvents(a, now: now, history: const Duration(seconds: 4));
      seedDemoEvents(b, now: now, history: const Duration(seconds: 4));

      final eventsA = await a.query(const EventFilter());
      final eventsB = await b.query(const EventFilter());
      expect(eventsA.map((event) => event.toJson()).toList(),
          eventsB.map((event) => event.toJson()).toList());
    });
  });

  test('incident scenario increases workflow failure probability', () {
    final balanced = <OperationalEvent>[];
    final incident = <OperationalEvent>[];
    for (var second = 0; second < 500; second++) {
      final time = DateTime.utc(2026, 12, 21).add(Duration(seconds: second));
      balanced.addAll(
        demoEventsAt(time, mathRandom(second),
            config: const DemoSeedConfig(
              environments: ['production'],
              scenario: DemoScenario.balanced,
            )),
      );
      incident.addAll(
        demoEventsAt(time, mathRandom(second),
            config: const DemoSeedConfig(
              environments: ['production'],
              scenario: DemoScenario.incident,
            )),
      );
    }
    final balancedFailures = balanced
        .where((event) => event.attributes['status'] == 'failed')
        .length;
    final incidentFailures = incident
        .where((event) => event.attributes['status'] == 'failed')
        .length;
    expect(incidentFailures, greaterThan(balancedFailures));
  });
}

dynamic mathRandom(int seed) => _SeededRandom(seed);

class _SeededRandom implements Random {
  _SeededRandom(this.seed);
  final int seed;
  @override
  bool nextBool() => nextInt(2) == 0;
  @override
  double nextDouble() => nextInt(1 << 24) / (1 << 24);
  @override
  int nextInt(int max) {
    _state = (_state * 1103515245 + 12345 + seed) & 0x7fffffff;
    return _state % max;
  }
  int _state = 1;
}
