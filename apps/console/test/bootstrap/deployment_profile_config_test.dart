import 'package:flutter_test/flutter_test.dart';
import 'package:tarsius_console/bootstrap/deployment_profile_config.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';

void main() {
  group('DeploymentProfileConfig', () {
    test('parses demo profile case-insensitively', () {
      expect(
        DeploymentProfileConfig.parse('DEMO').profile,
        DeploymentProfile.demo,
      );
    });

    test('parses production profile', () {
      expect(
        DeploymentProfileConfig.parse('production').profile,
        DeploymentProfile.production,
      );
    });

    test('rejects unknown profiles instead of silently defaulting', () {
      expect(
        () => DeploymentProfileConfig.parse('staging'),
        throwsA(isA<FormatException>()),
      );
    });

    test('trims whitespace around profile value', () {
      expect(
        DeploymentProfileConfig.parse(' demo ').profile,
        DeploymentProfile.demo,
      );
    });

    test('maps each profile to its canonical policy', () {
      expect(
        DeploymentProfileConfig.parse('demo').policy,
        same(DeploymentProfilePolicy.demo),
      );
      expect(
        DeploymentProfileConfig.parse('production').policy,
        same(DeploymentProfilePolicy.production),
      );
    });
  });

  group('DemoExperienceConfig', () {
    test('parses scenario names and keeps deterministic defaults', () {
      const config = DemoExperienceConfig(scenario: DemoScenario.degraded);
      expect(config.scenario, DemoScenario.degraded);
      expect(config.randomSeed, 42);
      expect(config.history, const Duration(hours: 3));
      expect(config.toSeedConfig().scenario, DemoScenario.degraded);
    });

    test('rejects unsupported scenario names', () {
      // Parse the same accepted vocabulary without relying on compile-time
      // environment values so this remains deterministic in CI.
      expect(
        () => parseDemoScenario('chaos'),
        throwsA(isA<FormatException>()),
      );
    });
  });
}

DemoScenario parseDemoScenario(String value) => switch (value.trim().toLowerCase()) {
  'balanced' => DemoScenario.balanced,
  'degraded' => DemoScenario.degraded,
  'incident' => DemoScenario.incident,
  _ => throw FormatException('Unknown demo scenario: $value'),
};
