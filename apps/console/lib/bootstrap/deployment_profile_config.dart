import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';

/// Resolves the deployment profile independently from Flutter build mode.
///
/// Select explicitly with:
/// `--dart-define=TARSIUS_PROFILE=demo` or
/// `--dart-define=TARSIUS_PROFILE=production`.
class DeploymentProfileConfig {
  const DeploymentProfileConfig(this.profile);

  static const environmentValue = String.fromEnvironment(
    'TARSIUS_PROFILE',
    defaultValue: 'demo',
  );

  final DeploymentProfile profile;

  static DeploymentProfileConfig fromEnvironment() => parse(environmentValue);

  static DeploymentProfileConfig parse(String value) {
    switch (value.trim().toLowerCase()) {
      case 'demo':
        return const DeploymentProfileConfig(DeploymentProfile.demo);
      case 'production':
        return const DeploymentProfileConfig(DeploymentProfile.production);
      default:
        throw FormatException(
          'Unknown TARSIUS_PROFILE "$value". Expected "demo" or "production".',
        );
    }
  }

  DeploymentProfilePolicy get policy =>
      DeploymentProfilePolicy.forProfile(profile);
}


/// Compile-time demo-only controls. These are intentionally separate from the
/// deployment profile: selecting a scenario never enables demo mode itself.
class DemoExperienceConfig {
  const DemoExperienceConfig({
    required this.scenario,
    this.randomSeed = 42,
    this.history = const Duration(hours: 3),
    this.feedInterval = const Duration(seconds: 2),
  });

  static const scenarioValue = String.fromEnvironment(
    'AOP_DEMO_SCENARIO',
    defaultValue: 'balanced',
  );
  static const randomSeed = int.fromEnvironment(
    'AOP_DEMO_SEED',
    defaultValue: 42,
  );
  static const historyMinutes = int.fromEnvironment(
    'AOP_DEMO_HISTORY_MINUTES',
    defaultValue: 180,
  );

  final DemoScenario scenario;
  final int randomSeed;
  final Duration history;
  final Duration feedInterval;

  static DemoExperienceConfig fromEnvironment() {
    final scenario = parseScenario(scenarioValue);
    if (historyMinutes <= 0) {
      throw FormatException('AOP_DEMO_HISTORY_MINUTES must be greater than 0.');
    }
    return DemoExperienceConfig(
      scenario: scenario,
      randomSeed: randomSeed,
      history: Duration(minutes: historyMinutes),
    );
  }

  static DemoScenario parseScenario(String value) =>
      switch (value.trim().toLowerCase()) {
        'balanced' => DemoScenario.balanced,
        'degraded' => DemoScenario.degraded,
        'incident' => DemoScenario.incident,
        _ => throw FormatException(
            'Unknown AOP_DEMO_SCENARIO "$value". '
            'Expected balanced, degraded or incident.',
          ),
      };

  DemoSeedConfig toSeedConfig() => DemoSeedConfig(
        scenario: scenario,
        randomSeed: randomSeed,
        history: history,
        step: const Duration(seconds: 2),
      );
}
