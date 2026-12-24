import 'package:flutter_test/flutter_test.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';

void main() {
  group('DashboardPresetCatalog', () {
    test('contains four operational presets with unique identifiers', () {
      final ids = DashboardPresetCatalog.all.map((preset) => preset.id).toSet();
      final dashboardIds = DashboardPresetCatalog.all
          .map((preset) => preset.dashboard.id)
          .toSet();
      expect(DashboardPresetCatalog.all, hasLength(4));
      expect(ids, hasLength(DashboardPresetCatalog.all.length));
      expect(dashboardIds, hasLength(DashboardPresetCatalog.all.length));
    });

    test('presets contain valid panels', () {
      for (final preset in DashboardPresetCatalog.all) {
        expect(preset.dashboard.panels, isNotEmpty, reason: preset.id);
        final ids = preset.dashboard.panels.map((panel) => panel.id).toSet();
        expect(
          ids,
          hasLength(preset.dashboard.panels.length),
          reason: preset.id,
        );
        for (final panel in preset.dashboard.panels) {
          expect(panel.colSpan, inInclusiveRange(1, 12));
          expect(panel.height, greaterThan(0));
          expect(panel.query, isNotNull);
        }
      }
    });

    test('lookup returns null for unknown identifiers', () {
      expect(DashboardPresetCatalog.byId('missing'), isNull);
      expect(DashboardPresetCatalog.byId('service-health'), isNotNull);
    });

    test('instantiate returns independent editable dashboard values', () {
      final first = DashboardPresetCatalog.instantiate('service-health');
      final second = DashboardPresetCatalog.instantiate('service-health');
      expect(first.id, second.id);
      expect(identical(first, second), isFalse);
      expect(identical(first.panels, second.panels), isFalse);
      expect(first.readOnly, isFalse);
      expect(
        DashboardPresetCatalog.byId('service-health')!.dashboard.name,
        'Service health',
      );
    });

    test('unknown preset instantiation fails explicitly', () {
      expect(
        () => DashboardPresetCatalog.instantiate('missing'),
        throwsArgumentError,
      );
    });
  });
}
