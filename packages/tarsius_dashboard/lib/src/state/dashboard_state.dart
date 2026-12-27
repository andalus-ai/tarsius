import 'dart:convert';

import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../templates/default_dashboards.dart';
import '../templates/dashboard_presets.dart';
import 'extension_state.dart';
import 'scope_state.dart';

/// Outcome of applying a newer catalog preset without overwriting user edits.
class PresetUpgradeResult {
  const PresetUpgradeResult({
    required this.dashboard,
    required this.upgraded,
    this.updatedPanels = 0,
    this.addedPanels = 0,
    this.preservedPanels = 0,
    this.removedPanels = 0,
    this.message = '',
  });

  final DashboardDefinition dashboard;
  final bool upgraded;
  final int updatedPanels;
  final int addedPanels;
  final int preservedPanels;
  final int removedPanels;
  final String message;
}

/// User-editable dashboards (persistence can be swapped by overriding this).
class UserDashboardsNotifier extends Notifier<List<DashboardDefinition>> {
  UserDashboardsNotifier([List<DashboardDefinition>? initial])
    : _initial = initial ?? defaultDashboards();
  final List<DashboardDefinition> _initial;

  @override
  List<DashboardDefinition> build() => _initial;

  void upsert(DashboardDefinition d) {
    final i = state.indexWhere((e) => e.id == d.id);
    state = i < 0 ? [...state, d] : ([...state]..[i] = d);
  }

  /// Installs a catalog preset once; repeat installs preserve user edits.
  DashboardDefinition installPreset(String presetId) {
    final preset = DashboardPresetCatalog.byId(presetId);
    if (preset == null) {
      throw ArgumentError.value(
        presetId,
        'presetId',
        'Unknown dashboard preset',
      );
    }
    final dashboardId = preset.dashboard.id;
    for (final dashboard in state) {
      if (dashboard.id == dashboardId) return dashboard;
    }
    final dashboard = DashboardPresetCatalog.instantiate(presetId);
    upsert(dashboard);
    return dashboard;
  }

  bool isPresetInstalled(String presetId) {
    final preset = DashboardPresetCatalog.byId(presetId);
    return preset != null && state.any((d) => d.id == preset.dashboard.id);
  }

  /// Upgrades a preset installation using its persisted prior baseline.
  ///
  /// Panels changed by the user and user-added panels are retained. Unchanged
  /// panels follow the new catalog version; unchanged panels removed from the
  /// catalog are removed. No downgrade or blind upgrade of legacy installs is
  /// attempted.
  PresetUpgradeResult upgradePreset(String presetId) {
    final preset = DashboardPresetCatalog.byId(presetId);
    if (preset == null) {
      throw ArgumentError.value(presetId, 'presetId', 'Unknown dashboard preset');
    }
    final index = state.indexWhere((d) => d.id == preset.dashboard.id);
    if (index < 0) {
      throw StateError('Preset $presetId is not installed');
    }
    final current = state[index];
    if (current.presetId != presetId ||
        current.presetVersion == null ||
        current.presetBaselinePanels.isEmpty) {
      return PresetUpgradeResult(
        dashboard: current,
        upgraded: false,
        message: 'This installation has no saved preset baseline. Reinstall as a new dashboard to enable safe upgrades.',
      );
    }
    if (preset.version <= current.presetVersion!) {
      return PresetUpgradeResult(
        dashboard: current,
        upgraded: false,
        message: 'The installed preset is already at the latest version.',
      );
    }

    bool same(PanelDefinition a, PanelDefinition b) =>
        jsonEncode(a.toJson()) == jsonEncode(b.toJson());

    final oldBaseline = {
      for (final panel in current.presetBaselinePanels) panel.id: panel,
    };
    final newPanels = {
      for (final panel in preset.dashboard.panels) panel.id: panel,
    };
    final currentById = {for (final panel in current.panels) panel.id: panel};
    var updated = 0;
    var added = 0;
    var preserved = 0;
    var removed = 0;
    final merged = <PanelDefinition>[];

    for (final panel in current.panels) {
      final old = oldBaseline[panel.id];
      final next = newPanels[panel.id];
      if (old == null) {
        merged.add(panel);
        preserved++;
      } else if (next == null) {
        if (!same(panel, old)) {
          merged.add(panel);
          preserved++;
        } else {
          removed++;
        }
      } else if (same(panel, old)) {
        merged.add(next.copyWith());
        if (!same(old, next)) updated++;
      } else {
        merged.add(panel);
        preserved++;
      }
    }

    for (final next in preset.dashboard.panels) {
      if (!currentById.containsKey(next.id)) {
        merged.add(next.copyWith());
        added++;
      }
    }

    final upgraded = current.copyWith(
      panels: merged,
      presetVersion: preset.version,
      presetBaselinePanels: preset.dashboard.panels
          .map((panel) => panel.copyWith())
          .toList(growable: false),
    );
    state = [...state]..[index] = upgraded;
    return PresetUpgradeResult(
      dashboard: upgraded,
      upgraded: true,
      updatedPanels: updated,
      addedPanels: added,
      preservedPanels: preserved,
      removedPanels: removed,
    );
  }

  void remove(String id) => state = state.where((d) => d.id != id).toList();
}

final userDashboardsProvider =
    NotifierProvider<UserDashboardsNotifier, List<DashboardDefinition>>(
      UserDashboardsNotifier.new,
    );

/// User dashboards plus read-only ones from extensions of the current application.
final dashboardsProvider = Provider<List<DashboardDefinition>>((ref) {
  final appId = ref.watch(scopeProvider.select((s) => s.applicationId));
  return [
    ...ref.watch(userDashboardsProvider),
    for (final e
        in ref.watch(extensionsProvider).where((e) => e.applicationId == appId))
      for (final d in e.dashboards()) d.copyWith(readOnly: true),
  ];
});

class SelectedDashboardNotifier extends Notifier<String?> {
  @override
  String? build() => null;
  void select(String? id) => state = id;
}

final selectedDashboardIdProvider =
    NotifierProvider<SelectedDashboardNotifier, String?>(
      SelectedDashboardNotifier.new,
    );

final activeDashboardProvider = Provider<DashboardDefinition?>((ref) {
  final all = ref.watch(dashboardsProvider);
  if (all.isEmpty) return null;
  final id = ref.watch(selectedDashboardIdProvider);
  return all.firstWhere((d) => d.id == id, orElse: () => all.first);
});
