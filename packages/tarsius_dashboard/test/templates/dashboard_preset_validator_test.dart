import 'package:flutter_test/flutter_test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_providers/tarsius_providers.dart';

void main() {
  group('DashboardPresetValidator', () {
    test('default simulated setup supports all built-in presets', () {
      for (final preset in DashboardPresetCatalog.all) {
        final result = DashboardPresetValidator.validate(
          preset,
          providers: const [
            ProviderConfig(
              id: 'sim',
              name: 'Simulated',
              type: ProviderType.simulated,
              baseUrl: '',
            ),
          ],
        );

        expect(result.isCompatible, isTrue, reason: preset.id);
        expect(result.issues, isEmpty, reason: preset.id);
      }
    });

    test('reports missing logs and traces capabilities by panel', () {
      final workflow = DashboardPresetCatalog.byId('workflow-execution')!;
      final result = DashboardPresetValidator.validate(
        workflow,
        providers: const [
          ProviderConfig(
            id: 'prom',
            name: 'Prometheus',
            type: ProviderType.prometheus,
            baseUrl: 'http://localhost:9090',
          ),
        ],
      );

      expect(result.isCompatible, isFalse);
      expect(result.issues.map((issue) => issue.panelId),
          contains('workflow-log-events'));
      expect(result.issues.single.code, 'provider-capability-missing');
      expect(result.issues.single.message, contains('logs'));
    });

    test('resolves explicit provider IDs instead of another provider alias', () {
      final source = DashboardPresetCatalog.byId('service-health')!;
      final panel = source.dashboard.panels.first.copyWith(
        query: source.dashboard.panels.first.query!.copyWith(
          providerId: 'missing-prometheus',
        ),
      );
      final preset = DashboardPreset(
        id: source.id,
        title: source.title,
        description: source.description,
        dashboard: source.dashboard.copyWith(panels: [panel]),
      );

      final result = DashboardPresetValidator.validate(
        preset,
        providers: const [
          ProviderConfig(
            id: 'sim',
            name: 'Simulated',
            type: ProviderType.simulated,
            baseUrl: '',
          ),
        ],
      );

      expect(result.isCompatible, isFalse);
      expect(result.issues.single.code, 'provider-capability-missing');
      expect(result.issues.single.message, contains('missing-prometheus'));
    });

    test('validates operational event store independently of telemetry providers', () {
      final preset = DashboardPresetCatalog.byId('application-operations')!;
      final result = DashboardPresetValidator.validate(
        preset,
        providers: const [
          ProviderConfig(
            id: 'prom',
            name: 'Prometheus',
            type: ProviderType.prometheus,
            baseUrl: 'http://localhost:9090',
          ),
        ],
        eventStoreAvailable: false,
      );

      expect(result.isCompatible, isFalse);
      expect(
        result.issues.any((issue) =>
            issue.code == 'event-store-unavailable' &&
            issue.panelId == 'workflow-events'),
        isTrue,
      );
    });

    test('reports remote capability as unverified without blocking installation', () {
      final preset = DashboardPresetCatalog.byId('incident-investigation')!;
      final result = DashboardPresetValidator.validate(
        preset,
        providers: const [],
        remoteQueryClientAvailable: true,
      );

      expect(result.isCompatible, isTrue);
      expect(result.warningCount, 3);
      expect(result.errorCount, 0);
      expect(result.issues.every((issue) =>
          issue.code == 'remote-capability-unverified'), isTrue);
    });

    test('reports a panel and query signal mismatch', () {
      final source = DashboardPresetCatalog.byId('application-operations')!;
      final panel = source.dashboard.panels.last.copyWith(
        query: QuerySpec(
          kind: SignalKind.metrics,
          expression: source.dashboard.panels.last.query!.expression,
          window: source.dashboard.panels.last.query!.window,
          limit: source.dashboard.panels.last.query!.limit,
        ),
      );
      final preset = DashboardPreset(
        id: source.id,
        title: source.title,
        description: source.description,
        dashboard: source.dashboard.copyWith(panels: [panel]),
      );

      final result = DashboardPresetValidator.validate(
        preset,
        providers: const [],
      );

      expect(result.issues.single.code, 'panel-signal-mismatch');
    });

    test('provider syntax rejection blocks preset installation', () async {
      final preset = DashboardPresetCatalog.byId('service-health')!;
      final provider = _PresetValidationProvider(
        QueryValidationStatus.invalid,
      );
      final result = await DashboardPresetValidator.validateQueries(
        preset,
        providers: [provider.config],
        registry: ProviderRegistry([provider]),
        resolveExpression: (expression) =>
            expression.replaceAll('{{application}}', 'demo-app'),
      );

      expect(provider.validatedExpressions.every((expression) =>
          !expression.contains('{{application}}')), isTrue);
      expect(result.isCompatible, isFalse);
      expect(
        result.issues.where((issue) =>
            issue.code == 'query-expression-invalid').length,
        preset.dashboard.panels.length,
      );
    });

    test('unsupported query validation is a warning, not a blocker', () async {
      final preset = DashboardPresetCatalog.byId('service-health')!;
      final provider = SimulatedProvider(
        const ProviderConfig(
          id: 'sim',
          name: 'Simulated',
          type: ProviderType.simulated,
          baseUrl: '',
        ),
      );
      final result = await DashboardPresetValidator.validateQueries(
        preset,
        providers: [provider.config],
        registry: ProviderRegistry([provider]),
      );

      expect(result.isCompatible, isTrue);
      expect(result.warningCount, preset.dashboard.panels.length);
      expect(
        result.issues.every(
          (issue) => issue.code == 'query-validation-unsupported',
        ),
        isTrue,
      );
    });


    test('unavailable provider validator is a warning, not a blocker', () async {
      final preset = DashboardPresetCatalog.byId('service-health')!;
      final provider = _PresetValidationProvider(
        QueryValidationStatus.unavailable,
      );
      final result = await DashboardPresetValidator.validateQueries(
        preset,
        providers: [provider.config],
        registry: ProviderRegistry([provider]),
      );

      expect(result.isCompatible, isTrue);
      expect(result.warningCount, preset.dashboard.panels.length);
      expect(
        result.issues.every(
          (issue) => issue.code == 'query-validation-unavailable',
        ),
        isTrue,
      );
    });

    test('remote query client keeps server-side validation unverified', () async {
      final preset = DashboardPresetCatalog.byId('service-health')!;
      final result = await DashboardPresetValidator.validateQueries(
        preset,
        providers: const [],
        registry: ProviderRegistry(const []),
        remoteQueryClientAvailable: true,
      );

      expect(result.isCompatible, isTrue);
      expect(result.warningCount, preset.dashboard.panels.length);
      expect(
        result.issues.every(
          (issue) => issue.code == 'remote-capability-unverified',
        ),
        isTrue,
      );
    });
  });
}

class _PresetValidationProvider extends SimulatedProvider
    implements QueryValidationProvider {
  _PresetValidationProvider(this.status)
      : super(const ProviderConfig(
          id: 'validator',
          name: 'Validator',
          type: ProviderType.simulated,
          baseUrl: '',
        ));

  final QueryValidationStatus status;
  final validatedExpressions = <String>[];

  @override
  Future<QueryValidationResult> validateQuery(
    QueryValidationRequest request,
  ) async {
    validatedExpressions.add(request.expression);
    return switch (status) {
      QueryValidationStatus.valid => QueryValidationResult.valid(),
      QueryValidationStatus.invalid =>
        QueryValidationResult.invalid(['Invalid test expression.']),
      QueryValidationStatus.unsupported => QueryValidationResult.unsupported(),
      QueryValidationStatus.unavailable =>
        QueryValidationResult.unavailable(),
    };
  }
}
