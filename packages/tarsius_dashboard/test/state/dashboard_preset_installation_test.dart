import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';

void main() {
  test('installs a preset and selects can be managed by the host', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(userDashboardsProvider.notifier);
    final before = container.read(userDashboardsProvider).length;

    final installed = notifier.installPreset('workflow-execution');

    expect(container.read(userDashboardsProvider), hasLength(before + 1));
    expect(installed.id, 'preset-workflow-execution');
    expect(notifier.isPresetInstalled('workflow-execution'), isTrue);
  });

  test(
    'reinstall returns existing customized dashboard without overwriting it',
    () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(userDashboardsProvider.notifier);
      final installed = notifier.installPreset('service-health');
      final customized = installed.copyWith(name: 'My service health');
      notifier.upsert(customized);
      final count = container.read(userDashboardsProvider).length;

      final repeated = notifier.installPreset('service-health');

      expect(repeated.name, 'My service health');
      expect(container.read(userDashboardsProvider), hasLength(count));
    },
  );

  test('unknown preset cannot be installed', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(
      () => container
          .read(userDashboardsProvider.notifier)
          .installPreset('unknown'),
      throwsArgumentError,
    );
  });
}
