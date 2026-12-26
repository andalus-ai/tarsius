import 'dart:convert';

import 'package:tarsius_core/tarsius_core.dart';
import 'package:test/test.dart';

void main() {
  test('renderQuery substitutes scope variables', () {
    const scope = TarsiusScope(
      organizationId: 'o',
      applicationId: 'gamelan',
      environmentId: 'prod',
    );
    expect(
      renderQuery('up{app="{{application}}",env="{{environment}}"}', scope),
      'up{app="gamelan",env="prod"}',
    );
  });

  test('dashboard JSON round trip preserves preset upgrade metadata', () {
    const panel = PanelDefinition(
      id: 'p',
      title: 'P',
      type: PanelType.stat,
      query: QuerySpec(kind: SignalKind.metrics, expression: 'metric'),
    );
    const dashboard = DashboardDefinition(
      id: 'preset-example',
      name: 'Example',
      panels: [panel],
      presetId: 'example',
      presetVersion: 3,
      presetBaselinePanels: [panel],
    );
    final restored = DashboardDefinition.fromJson(
      jsonDecode(jsonEncode(dashboard.toJson())) as Map<String, dynamic>,
    );

    expect(restored.presetId, 'example');
    expect(restored.presetVersion, 3);
    expect(restored.presetBaselinePanels.single.toJson(), panel.toJson());
  });

  test('dashboard JSON round trip preserves panels and queries', () {
    const d = DashboardDefinition(
      id: 'd',
      name: 'D',
      panels: [
        PanelDefinition(
          id: 'p',
          title: 'P',
          type: PanelType.gauge,
          unit: 'percentunit',
          min: 0,
          max: 1,
          warnAt: .7,
          query: QuerySpec(kind: SignalKind.metrics, expression: 'x'),
        ),
      ],
    );
    final back = DashboardDefinition.fromJson(
      jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>,
    );
    expect(back.panels.single.query, d.panels.single.query);
    expect(back.panels.single.warnAt, .7);
  });
}
