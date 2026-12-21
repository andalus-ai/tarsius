import 'package:tarsius_alerting/tarsius_alerting.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_persistence/tarsius_persistence.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InMemoryKeyValueStore data;
  late InMemoryKeyValueStore secrets;

  setUp(() {
    data = InMemoryKeyValueStore();
    secrets = InMemoryKeyValueStore();
  });

  Future<TarsiusPersistence> open() =>
      TarsiusPersistence.open(store: data, secrets: secrets);

  const prom = ProviderConfig(
    id: 'prom-1',
    name: 'Prom',
    type: ProviderType.prometheus,
    baseUrl: 'http://x:9090',
    bearerToken: 's3cret',
  );

  test(
    'provider tokens go to the secret store, never the data store',
    () async {
      final p = await open();
      await p.saveProviders([prom]);
      expect(data.data['tarsius.providers'], isNot(contains('s3cret')));
      expect(secrets.data[TarsiusPersistence.tokenKey('prom-1')], 's3cret');

      final reopened = await open();
      expect(reopened.overrides, isNotEmpty);
    },
  );

  test('removing a provider deletes its stored token', () async {
    final p = await open();
    await p.saveProviders([prom]);
    await p.saveProviders(const []);
    expect(secrets.data, isEmpty);
  });

  test('rules and incidents round-trip', () async {
    final p = await open();
    final rules = defaultAlertRules();
    await p.saveRules(rules);
    final incident = Incident(
      id: 'inc-7',
      ruleId: rules.first.id,
      ruleName: 'x',
      series: 's',
      severity: AlertSeverity.critical,
      status: IncidentStatus.open,
      openedAt: DateTime.utc(2026, 12, 20),
      scope: rules.first.scope,
      comparator: AlertComparator.gt,
      threshold: 1,
      firstValue: 2,
      worstValue: 3,
      lastValue: 2,
    );
    await p.saveIncidents([incident]);

    final reopened = await open();
    expect(reopened.issues, isEmpty);
    expect(
      data.data.keys,
      containsAll(['tarsius.alertRules', 'tarsius.incidents']),
    );
  });

  test('corrupt data is backed up, reported and ignored', () async {
    data.data['tarsius.dashboards'] = '{not json';
    final p = await open();
    expect(p.issues.single, contains('tarsius.dashboards'));
    expect(data.data['tarsius.dashboards.corrupt'], '{not json');
  });

  test('clearAll removes saved data and tokens', () async {
    final p = await open();
    await p.saveProviders([prom]);
    await p.saveScope(
      const TarsiusScope(
        organizationId: 'o',
        applicationId: 'a',
        environmentId: 'e',
      ),
    );
    await p.clearAll();
    expect(data.data, isEmpty);
    expect(secrets.data, isEmpty);
  });

  test('theme mode is saved, restored and cleared', () async {
    final p = await open();
    await p.saveThemeMode(ThemeMode.dark);
    expect(data.data['tarsius.themeMode'], contains('dark'));
    expect((await open()).overrides, isNotEmpty);
    await p.clearAll();
    expect(data.data.containsKey('tarsius.themeMode'), isFalse);
  });
}
