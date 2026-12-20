import 'package:flutter_test/flutter_test.dart';
import 'package:tarsius_console/bootstrap/deployment_profile_config.dart';
import 'package:tarsius_core/tarsius_core.dart';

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
}
