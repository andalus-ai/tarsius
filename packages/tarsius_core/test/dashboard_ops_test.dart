import 'package:tarsius_core/tarsius_core.dart';
import 'package:test/test.dart';

DashboardDefinition board() => DashboardDefinition(
      id: 'd',
      name: 'D',
      panels: [
        defaultPanelFor(PanelType.stat, id: 'a'),
        defaultPanelFor(PanelType.gauge, id: 'b'),
        defaultPanelFor(PanelType.timeSeries, id: 'c'),
      ],
    );

List<String> ids(DashboardDefinition d) => d.panels.map((p) => p.id).toList();

void main() {
  test('addPanel keeps ids unique', () {
    final d = addPanel(board(), defaultPanelFor(PanelType.stat, id: 'a'));
    expect(ids(d), ['a', 'b', 'c', 'a-2']);
  });

  test('movePanel swaps neighbours and clamps at the ends', () {
    expect(ids(movePanel(board(), 'c', -1)), ['a', 'c', 'b']);
    expect(ids(movePanel(board(), 'a', -1)), ['a', 'b', 'c']);
    expect(ids(movePanel(board(), 'a', 5)), ['b', 'c', 'a']);
    expect(identical(movePanel(board(), 'zzz', 1).panels.length, 3), isTrue);
  });

  test('duplicate inserts a uniquely named copy right after the source', () {
    final d = duplicatePanel(duplicatePanel(board(), 'b'), 'b');
    expect(ids(d), ['a', 'b', 'b-copy-2', 'b-copy', 'c']);
    expect(d.panels[3].title, endsWith('(copy)'));
  });

  test('replace and remove', () {
    final edited = replacePanel(
      board(),
      board().panels[1].copyWith(title: 'CPU'),
    );
    expect(edited.panels[1].title, 'CPU');
    expect(ids(removePanel(edited, 'b')), ['a', 'c']);
  });

  test('every default panel is valid and matches its signal kind', () {
    for (final t in PanelType.values) {
      final p = defaultPanelFor(t);
      expect(validatePanel(p), isEmpty, reason: t.name);
      expect(p.query!.kind, kindFor(t), reason: t.name);
    }
  });

  test('validation reports bad input', () {
    final bad = PanelDefinition(
      id: 'x',
      title: ' ',
      type: PanelType.gauge,
      colSpan: 20,
      height: 10,
      min: 5,
      max: 1,
      warnAt: 9,
      errorAt: 2,
      query: const QuerySpec(kind: SignalKind.metrics, expression: ''),
    );
    expect(validatePanel(bad).length, greaterThanOrEqualTo(6));
    expect(
      validatePanel(defaultPanelFor(PanelType.eventStream)),
      isEmpty,
    ); // empty expression ok
  });
}
