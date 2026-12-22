import 'package:tarsius_alerting/tarsius_alerting.dart';
import 'package:tarsius_alerts/tarsius_alerts.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'json_repository.dart';

/// Restores saved state at startup (as provider overrides) and saves changes.
///
/// * [store] holds ordinary data. [secrets] holds provider bearer tokens only,
///   so the data store never contains credentials.
/// * Nothing saved yet → the app's built-in defaults apply.
class TarsiusPersistence {
  TarsiusPersistence._(this._store, this._secrets);

  final KeyValueStore _store;
  final KeyValueStore _secrets;

  /// Problems found while loading or saving; surface them to the user.
  final List<String> issues = [];

  List<DashboardDefinition>? _dashboards;
  List<AlertRule>? _rules;
  List<ProviderConfig>? _providers;
  List<Incident>? _incidents;
  TarsiusScope? _scope;
  Duration? _refresh;
  ThemeMode? _theme;
  Set<String> _tokenIds = {};

  static String tokenKey(String providerId) =>
      'tarsius.provider-token.$providerId';

  final _dashboardsRepo = JsonRepository<List<DashboardDefinition>>(
    key: 'tarsius.dashboards',
    encode: (v) => v.map((d) => d.toJson()).toList(),
    decode: (j) => decodeList(j, DashboardDefinition.fromJson),
  );
  final _rulesRepo = JsonRepository<List<AlertRule>>(
    key: 'tarsius.alertRules',
    encode: (v) => v.map((r) => r.toJson()).toList(),
    decode: (j) => decodeList(j, AlertRule.fromJson),
  );
  final _providersRepo = JsonRepository<List<ProviderConfig>>(
    key: 'tarsius.providers',
    encode: (v) => v.map((c) => c.toJson()).toList(),
    decode: (j) => decodeList(j, ProviderConfig.fromJson),
  );
  final _incidentsRepo = JsonRepository<List<Incident>>(
    key: 'tarsius.incidents',
    encode: (v) => v.map((i) => i.toJson()).toList(),
    decode: (j) => decodeList(j, IncidentJson.fromJson),
  );
  final _scopeRepo = JsonRepository<TarsiusScope>(
    key: 'tarsius.scope',
    encode: (v) => v.toJson(),
    decode: (j) => TarsiusScope.fromJson(Map<String, dynamic>.from(j as Map)),
  );
  final _refreshRepo = JsonRepository<Duration>(
    key: 'tarsius.refreshSeconds',
    encode: (v) => v.inSeconds,
    decode: (j) => Duration(seconds: j as int),
  );

  final _themeRepo = JsonRepository<ThemeMode>(
    key: 'tarsius.themeMode',
    encode: (v) => v.name,
    decode: (j) => ThemeMode.values.byName(j as String),
  );

  static Future<TarsiusPersistence> open({
    required KeyValueStore store,
    required KeyValueStore secrets,
  }) async {
    final p = TarsiusPersistence._(store, secrets);
    p._dashboards = await p._dashboardsRepo.load(store, p.issues);
    p._rules = await p._rulesRepo.load(store, p.issues);
    p._incidents = await p._incidentsRepo.load(store, p.issues);
    p._scope = await p._scopeRepo.load(store, p.issues);
    p._refresh = await p._refreshRepo.load(store, p.issues);
    p._theme = await p._themeRepo.load(store, p.issues);

    final configs = await p._providersRepo.load(store, p.issues);
    if (configs != null) {
      final withTokens = <ProviderConfig>[];
      for (final c in configs) {
        String? token;
        try {
          token = await secrets.read(tokenKey(c.id));
        } catch (e) {
          p.issues.add('Could not read the saved token for "${c.name}" ($e).');
        }
        if (token != null) p._tokenIds.add(c.id);
        withTokens.add(token == null ? c : c.copyWith(bearerToken: token));
      }
      p._providers = withTokens;
    }
    return p;
  }

  /// Overrides that seed the app with whatever was saved.
  List<Override> get overrides => [
    if (_dashboards != null)
      userDashboardsProvider.overrideWith(
        () => UserDashboardsNotifier(_dashboards),
      ),
    if (_rules != null)
      alertRulesProvider.overrideWith(() => AlertRulesNotifier(_rules)),
    if (_providers != null)
      providerConfigsProvider.overrideWith(
        () => ProviderConfigsNotifier(_providers),
      ),
    if (_scope != null) scopeProvider.overrideWith(() => ScopeNotifier(_scope)),
    if (_refresh != null)
      refreshIntervalProvider.overrideWith(
        () => RefreshIntervalNotifier(_refresh),
      ),
    if (_theme != null)
      themeModeProvider.overrideWith(() => ThemeModeNotifier(_theme)),
    if (_incidents != null)
      restoredIncidentsProvider.overrideWithValue(_incidents!),
  ];

  Future<void> saveDashboards(List<DashboardDefinition> v) =>
      _guard('dashboards', () => _dashboardsRepo.save(_store, v));
  Future<void> saveRules(List<AlertRule> v) =>
      _guard('alert rules', () => _rulesRepo.save(_store, v));
  Future<void> saveIncidents(List<Incident> v) =>
      _guard('incidents', () => _incidentsRepo.save(_store, v));
  Future<void> saveScope(TarsiusScope v) =>
      _guard('scope', () => _scopeRepo.save(_store, v));
  Future<void> saveRefresh(Duration v) =>
      _guard('refresh interval', () => _refreshRepo.save(_store, v));

  Future<void> saveThemeMode(ThemeMode v) =>
      _guard('theme', () => _themeRepo.save(_store, v));

  /// Saves provider configs without tokens; tokens go to the secret store and
  /// tokens of removed providers are deleted.
  Future<void> saveProviders(List<ProviderConfig> v) =>
      _guard('providers', () async {
        await _providersRepo.save(_store, v);
        final withToken = {
          for (final c in v)
            if ((c.bearerToken ?? '').isNotEmpty) c.id: c.bearerToken!,
        };
        for (final e in withToken.entries) {
          await _secrets.write(tokenKey(e.key), e.value);
        }
        for (final stale in _tokenIds.difference(withToken.keys.toSet())) {
          await _secrets.delete(tokenKey(stale));
        }
        _tokenIds = withToken.keys.toSet();
      });

  /// Deletes everything this class saved (takes effect on next start).
  Future<void> clearAll() async {
    await _dashboardsRepo.clear(_store);
    await _rulesRepo.clear(_store);
    await _incidentsRepo.clear(_store);
    await _scopeRepo.clear(_store);
    await _refreshRepo.clear(_store);
    await _themeRepo.clear(_store);
    await _providersRepo.clear(_store);
    for (final id in _tokenIds) {
      await _secrets.delete(tokenKey(id));
    }
    _tokenIds = {};
  }

  Future<void> _guard(String what, Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      issues.add('Could not save $what ($e).');
    }
  }
}
