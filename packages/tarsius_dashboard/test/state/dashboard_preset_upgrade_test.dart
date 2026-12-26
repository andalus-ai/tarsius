import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';

List<PanelDefinition> versionOnePanels(DashboardDefinition installed) =>
    installed.panels.map((panel) {
      if (panel.id == 'latency') return panel.copyWith(title: 'p95 latency');
      return panel.copyWith();
    }).toList();

DashboardDefinition asVersionOne(DashboardDefinition installed) {
  final baseline = versionOnePanels(installed);
  return DashboardDefinition(
    id: installed.id,
    name: installed.name,
    description: installed.description,
    panels: baseline,
    presetId: installed.presetId,
    presetVersion: 1,
    presetBaselinePanels: baseline,
  );
}

void main() {
  group('preset upgrades', () {
    test('updates changed catalog panels and persists the new baseline', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(userDashboardsProvider.notifier);
      final installed = notifier.installPreset('service-health');
      notifier.upsert(asVersionOne(installed));

      final result = notifier.upgradePreset('service-health');

      expect(result.upgraded, isTrue);
      expect(result.dashboard.presetVersion, 2);
      expect(result.updatedPanels, 1);
      expect(
        result.dashboard.panels.singleWhere((p) => p.id == 'latency').title,
        'p95 request latency',
      );
      final restored = DashboardDefinition.fromJson(result.dashboard.toJson());
      expect(restored.presetId, 'service-health');
      expect(restored.presetVersion, 2);
      expect(restored.presetBaselinePanels, hasLength(installed.panels.length));
    });

    test('preserves customized and user-added panels', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(userDashboardsProvider.notifier);
      final installed = notifier.installPreset('service-health');
      final previous = asVersionOne(installed);
      final panels = [
        previous.panels.first.copyWith(title: 'My availability'),
        previous.panels[1],
        previous.panels[2].copyWith(title: 'My latency'),
        ...previous.panels.skip(3),
        const PanelDefinition(
          id: 'my-custom-panel',
          title: 'Custom panel',
          type: PanelType.stat,
        ),
      ];
      notifier.upsert(previous.copyWith(panels: panels));

      final result = notifier.upgradePreset('service-health');

      expect(result.upgraded, isTrue);
      expect(result.dashboard.panels.first.title, 'My availability');
      expect(result.dashboard.panels.any((p) => p.id == 'my-custom-panel'), isTrue);
      expect(result.dashboard.panels.singleWhere((p) => p.id == 'latency').title,
          'My latency');
      expect(result.preservedPanels, 3);
      expect(result.updatedPanels, 0);
    });

    test('does not downgrade or repeat an already applied upgrade', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(userDashboardsProvider.notifier);
      final installed = notifier.installPreset('service-health');
      notifier.upsert(asVersionOne(installed));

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
