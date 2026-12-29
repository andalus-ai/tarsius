import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';

import 'dashboard_presets.dart';

enum PresetIssueSeverity { warning, error }

class DashboardPresetValidationIssue {
  const DashboardPresetValidationIssue({
    required this.panelId,
    required this.panelTitle,
    required this.code,
    required this.message,
    this.severity = PresetIssueSeverity.error,
  });

  final String panelId;
  final String panelTitle;
  final String code;
  final String message;
  final PresetIssueSeverity severity;
}

class DashboardPresetValidationResult {
  const DashboardPresetValidationResult(this.issues);

  final List<DashboardPresetValidationIssue> issues;

  bool get isCompatible =>
      !issues.any((issue) => issue.severity == PresetIssueSeverity.error);

  int get errorCount =>
      issues.where((issue) => issue.severity == PresetIssueSeverity.error).length;
  int get warningCount =>
      issues.where((issue) => issue.severity == PresetIssueSeverity.warning).length;
}

/// Checks preset signal compatibility and delegates expression validation to
/// optional provider validators. It does not implement backend query parsers.
class DashboardPresetValidator {
  DashboardPresetValidator._();

  static DashboardPresetValidationResult validate(
    DashboardPreset preset, {
    required List<ProviderConfig> providers,
    bool eventStoreAvailable = true,
    bool remoteQueryClientAvailable = false,
  }) {
    final issues = <DashboardPresetValidationIssue>[];
    for (final panel in preset.dashboard.panels) {
      final query = panel.query;
      if (query == null) {
        issues.add(_issue(
          panel,
          'missing-query',
          'This panel has no query configured.',
        ));
        continue;
      }

      final expectedKind = _kindForPanel(panel.type);
      if (expectedKind != null && query.kind != expectedKind) {
        issues.add(_issue(
          panel,
          'panel-signal-mismatch',
          'Panel type ${panel.type.name} expects ${expectedKind.name} data, but its query is ${query.kind.name}.',
        ));
        continue;
      }

      if (query.kind == SignalKind.events) {
        if (!eventStoreAvailable) {
          issues.add(_issue(
            panel,
            'event-store-unavailable',
            'This panel requires the operational event store.',
          ));
        }
        continue;
      }

      final capability = _capabilityFor(query.kind);
      if (capability == null) continue;
      final target = query.providerId;
      if (target != null &&
          target.startsWith('@') &&
          target != '@${query.kind.name}') {
        issues.add(_issue(
          panel,
          'provider-alias-mismatch',
          'Provider alias "$target" does not match the ${query.kind.name} signal.',
        ));
        continue;
      }
      if (remoteQueryClientAvailable) {
        issues.add(_issue(
          panel,
          'remote-capability-unverified',
          'The connected remote query client does not expose capability metadata; verify that the server can query ${query.kind.name}.',
          severity: PresetIssueSeverity.warning,
        ));
        continue;
      }
      final candidates = target == null || target.startsWith('@')
          ? providers.where((provider) =>
              provider.type != ProviderType.events &&
              provider.type.capabilities.contains(capability))
          : providers.where((provider) => provider.id == target);

      final matching = candidates.where(
        (provider) => provider.type.capabilities.contains(capability),
      );
      if (matching.isEmpty) {
        issues.add(_issue(
          panel,
          'provider-capability-missing',
          target != null && !target.startsWith('@')
              ? 'Configured provider "$target" is missing or does not support ${query.kind.name}.'
              : 'No configured provider supports ${query.kind.name}. Add a compatible provider before installing this preset.',
        ));
      }
    }
    return DashboardPresetValidationResult(List.unmodifiable(issues));
  }

  /// Performs capability checks and then asks the selected local provider
  /// to validate each supported query without executing it.
  ///
  /// Unsupported and unavailable validators are warnings; only an explicit
  /// provider rejection blocks installation. Remote query clients retain the
  /// existing capability-unverified warning because their server-side
  /// validation contract is not currently exposed to the console.
  static Future<DashboardPresetValidationResult> validateQueries(
    DashboardPreset preset, {
    required List<ProviderConfig> providers,
    required ProviderRegistry registry,
    String Function(String expression)? resolveExpression,
    bool eventStoreAvailable = true,
    bool remoteQueryClientAvailable = false,
  }) async {
    final base = validate(
      preset,
      providers: providers,
      eventStoreAvailable: eventStoreAvailable,
      remoteQueryClientAvailable: remoteQueryClientAvailable,
    );
    if (remoteQueryClientAvailable) return base;

    final issues = [...base.issues];
    for (final panel in preset.dashboard.panels) {
      final query = panel.query;
      if (query == null || query.kind == SignalKind.events) continue;
      if (base.issues.any((issue) =>
          issue.panelId == panel.id &&
          (issue.code == 'panel-signal-mismatch' ||
              issue.code == 'provider-capability-missing' ||
              issue.code == 'provider-alias-mismatch'))) {
        continue;
      }

      final result = await registry.validateQuery(
        query.providerId,
        QueryValidationRequest(
          kind: query.kind,
          expression: resolveExpression?.call(query.expression) ??
              query.expression,
        ),
      );
      switch (result.status) {
        case QueryValidationStatus.valid:
          break;
        case QueryValidationStatus.invalid:
          issues.add(_issue(
            panel,
            'query-expression-invalid',
            result.diagnostics.isEmpty
                ? 'The provider rejected this query expression.'
                : result.diagnostics.join(' '),
          ));
        case QueryValidationStatus.unsupported:
          issues.add(_issue(
            panel,
            'query-validation-unsupported',
            result.diagnostics.isEmpty
                ? 'The provider does not support non-executing query validation; syntax was not verified.'
                : result.diagnostics.join(' '),
            severity: PresetIssueSeverity.warning,
          ));
        case QueryValidationStatus.unavailable:
          issues.add(_issue(
            panel,
            'query-validation-unavailable',
            result.diagnostics.isEmpty
                ? 'The provider query validator is temporarily unavailable; syntax was not verified.'
                : result.diagnostics.join(' '),
            severity: PresetIssueSeverity.warning,
          ));
      }
    }
    return DashboardPresetValidationResult(List.unmodifiable(issues));
  }

  static SignalKind? _kindForPanel(PanelType type) => switch (type) {
        PanelType.timeSeries ||
        PanelType.stat ||
        PanelType.gauge ||
        PanelType.serviceStatus => SignalKind.metrics,
        PanelType.logStream => SignalKind.logs,
        PanelType.traceList => SignalKind.traces,
        PanelType.eventStream => SignalKind.events,
      };

  static ProviderCapability? _capabilityFor(SignalKind kind) => switch (kind) {
        SignalKind.metrics => ProviderCapability.metrics,
        SignalKind.logs => ProviderCapability.logs,
        SignalKind.traces => ProviderCapability.traces,
        SignalKind.events => null,
      };

  static DashboardPresetValidationIssue _issue(
    PanelDefinition panel,
    String code,
    String message, {
    PresetIssueSeverity severity = PresetIssueSeverity.error,
  }) =>
      DashboardPresetValidationIssue(
        panelId: panel.id,
        panelTitle: panel.title,
        code: code,
        message: message,
        severity: severity,
      );
}
