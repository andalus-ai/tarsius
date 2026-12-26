import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';

void main() {
  group('preset upgrades', () {
    test('updates catalog-owned panels and persists the new baseline', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(userDashboardsProvider.notifier);
      final installed = notifier.installPreset('service-health');
      final oldVersion = installed.copyWith(presetVersion: 0);
      notifier.upsert(oldVersion);

      final result = notifier.upgradePreset('service-health');

      expect(result.upgraded, isTrue);
      expect(result.dashboard.presetVersion, 1);
      expect(result.dashboard.presetBaselinePanels, hasLength(installed.panels.length));
      final restored = DashboardDefinition.fromJson(result.dashboard.toJson());
      expect(restored.presetId, 'service-health');
      expect(restored.presetVersion, 1);
      expect(restored.presetBaselinePanels, hasLength(installed.panels.length));
    });

    test('preserves customized and user-added panels', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(userDashboardsProvider.notifier);
      final installed = notifier.installPreset('service-health');
      final panels = [
        installed.panels.first.copyWith(title: 'My availability'),
        ...installed.panels.skip(1),
        const PanelDefinition(
          id: 'my-custom-panel',
          title: 'Custom panel',
          type: PanelType.stat,
        ),
      ];
      notifier.upsert(installed.copyWith(
        presetVersion: 0,
        panels: panels,
      ));

      final result = notifier.upgradePreset('service-health');

      expect(result.upgraded, isTrue);
      expect(result.dashboard.panels.first.title, 'My availability');
      expect(result.dashboard.panels.any((p) => p.id == 'my-custom-panel'), isTrue);
      expect(result.preservedPanels, 2);
    });

    test('does not downgrade or repeat an already applied upgrade', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(userDashboardsProvider.notifier);
      notifier.installPreset('service-health');
      final first = notifier.upgradePreset('service-health');
      final second = notifier.upgradePreset('service-health');

      expect(first.upgraded, isTrue);
      expect(second.upgraded, isFalse);
      expect(second.message, contains('latest version'));
    });

    test('refuses blind upgrade when an installation has no baseline', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(userDashboardsProvider.notifier);
      final installed = notifier.installPreset('service-health');
      notifier.upsert(DashboardDefinition(
        id: installed.id,
        name: installed.name,
        description: installed.description,
        panels: installed.panels,
      ));

      final result = notifier.upgradePreset('service-health');

      expect(result.upgraded, isFalse);
      expect(result.message, contains('no saved preset baseline'));
    });
  });
}
