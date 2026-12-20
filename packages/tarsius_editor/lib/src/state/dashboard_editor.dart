import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_core/tarsius_core.dart'
    as ops
    show addPanel, replacePanel, removePanel, movePanel, duplicatePanel;
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class EditorState {
  const EditorState({
    this.editing = false,
    this.undo = const [],
    this.redo = const [],
  });
  final bool editing;
  final List<DashboardDefinition> undo;
  final List<DashboardDefinition> redo;

  bool get canUndo => undo.isNotEmpty;
  bool get canRedo => redo.isNotEmpty;

  EditorState copyWith({
    bool? editing,
    List<DashboardDefinition>? undo,
    List<DashboardDefinition>? redo,
  }) => EditorState(
    editing: editing ?? this.editing,
    undo: undo ?? this.undo,
    redo: redo ?? this.redo,
  );
}

/// All dashboard mutations go through here so each is undoable. Only user
/// dashboards can be changed; extension dashboards are duplicated first.
class DashboardEditorNotifier extends Notifier<EditorState> {
  static const _maxHistory = 30;

  @override
  EditorState build() => const EditorState();

  UserDashboardsNotifier get _store =>
      ref.read(userDashboardsProvider.notifier);

  DashboardDefinition? _find(String id) {
    for (final d in ref.read(userDashboardsProvider)) {
      if (d.id == id) return d;
    }
    return null;
  }

  List<DashboardDefinition> _cap(List<DashboardDefinition> l) =>
      l.length > _maxHistory ? l.sublist(l.length - _maxHistory) : l;

  void _select(String? id) =>
      ref.read(selectedDashboardIdProvider.notifier).select(id);

  void _require() =>
      ref.read(accessCheckerProvider).require(Permission.dashboardsWrite);

  bool get _allowed =>
      ref.read(accessCheckerProvider).canAnywhere(Permission.dashboardsWrite);

  void setEditing(bool value) {
    if (value) _require();
    state = state.copyWith(editing: value);
  }

  void _apply(
    String id,
    DashboardDefinition Function(DashboardDefinition) change,
  ) {
    if (!_allowed) return;
    final before = _find(id);
    if (before == null) return;
    final after = change(before);
    if (identical(after, before)) return;
    _store.upsert(after);
    state = state.copyWith(undo: _cap([...state.undo, before]), redo: const []);
  }

  void addPanel(String id, PanelDefinition p) =>
      _apply(id, (d) => ops.addPanel(d, p));
  void updatePanel(String id, PanelDefinition p) =>
      _apply(id, (d) => ops.replacePanel(d, p));
  void removePanel(String id, String panelId) =>
      _apply(id, (d) => ops.removePanel(d, panelId));
  void movePanel(String id, String panelId, int delta) =>
      _apply(id, (d) => ops.movePanel(d, panelId, delta));
  void duplicatePanel(String id, String panelId) =>
      _apply(id, (d) => ops.duplicatePanel(d, panelId));
  void updateProperties(String id, String name, String description) =>
      _apply(id, (d) => d.copyWith(name: name, description: description));

  /// Creates an empty dashboard, selects it and switches to edit mode.
  String createDashboard(String name, String description) {
    _require();
    final id = 'dash-${DateTime.now().millisecondsSinceEpoch}';
    _store.upsert(
      DashboardDefinition(
        id: id,
        name: name,
        description: description,
        panels: const [],
      ),
    );
    _select(id);
    state = state.copyWith(editing: true);
    return id;
  }

  /// Copies any dashboard (including read-only extension ones) into an editable one.
  String? duplicateDashboard(String id) {
    _require();
    final source = ref.read(dashboardsProvider).where((d) => d.id == id);
    if (source.isEmpty) return null;
    final newId = 'dash-${DateTime.now().millisecondsSinceEpoch}';
    _store.upsert(
      source.first.copyWith(
        id: newId,
        name: '${source.first.name} (copy)',
        readOnly: false,
      ),
    );
    _select(newId);
    state = state.copyWith(editing: true);
    return newId;
  }

  void deleteDashboard(String id) {
    _require();
    _store.remove(id);
    _select(null);
    state = EditorState(
      editing: false,
      undo: state.undo.where((d) => d.id != id).toList(),
      redo: state.redo.where((d) => d.id != id).toList(),
    );
  }

  void undo() {
    if (!state.canUndo || !_allowed) return;
    final snapshot = state.undo.last;
    final current = _find(snapshot.id);
    _store.upsert(snapshot);
    state = state.copyWith(
      undo: state.undo.sublist(0, state.undo.length - 1),
      redo: current == null ? state.redo : _cap([...state.redo, current]),
    );
  }

  void redo() {
    if (!state.canRedo || !_allowed) return;
    final snapshot = state.redo.last;
    final current = _find(snapshot.id);
    _store.upsert(snapshot);
    state = state.copyWith(
      redo: state.redo.sublist(0, state.redo.length - 1),
      undo: current == null ? state.undo : _cap([...state.undo, current]),
    );
  }
}

final dashboardEditorProvider =
    NotifierProvider<DashboardEditorNotifier, EditorState>(
      DashboardEditorNotifier.new,
    );
