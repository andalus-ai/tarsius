import 'package:tarsius_core/tarsius_core.dart';
import 'package:test/test.dart';

void main() {
  group('DeploymentProfilePolicy', () {
    test('demo accepts local auth, local persistence and simulated telemetry',
        () {
      const capabilities = DeploymentCapabilities(
        authentication: AuthenticationMode.local,
        persistence: PersistenceMode.local,
        telemetry: TelemetryMode.simulated,
      );

      expect(DeploymentProfilePolicy.demo.validate(capabilities), isEmpty);
    });

    test('demo rejects disabled authentication and real telemetry', () {
      const capabilities = DeploymentCapabilities(
        authentication: AuthenticationMode.disabled,
        persistence: PersistenceMode.local,
        telemetry: TelemetryMode.direct,
      );

      expect(
        DeploymentProfilePolicy.demo.validate(capabilities),
        containsAll([
          'Demo profile requires simulated telemetry.',
          'Demo profile requires authentication to remain enabled.',
        ]),
      );
    });

    test('production accepts only hardened capabilities', () {
      const capabilities = DeploymentCapabilities(
        authentication: AuthenticationMode.remote,
        persistence: PersistenceMode.remote,
        telemetry: TelemetryMode.gateway,
        tlsEnabled: true,
        secretsManagedExternally: true,
        serverSideAuthorization: true,
        auditExportEnabled: true,
      );

      expect(
          DeploymentProfilePolicy.production.validate(capabilities), isEmpty);
    });

    test('production reports every missing security requirement', () {
      const capabilities = DeploymentCapabilities(
        authentication: AuthenticationMode.local,
        persistence: PersistenceMode.local,
        telemetry: TelemetryMode.simulated,
      );

      expect(
        DeploymentProfilePolicy.production.validate(capabilities),
        containsAll([
          'Production requires remote authentication.',
          'Production requires remote persistent storage.',
          'Production telemetry must be routed through a gateway.',
          'Production requires TLS for external connections.',
          'Production requires an external secret manager.',
          'Production requires server-side authorization.',
          'Production requires audit export/retention.',
        ]),
      );
    });

    test('profile resolver returns the canonical policy', () {
      expect(
        DeploymentProfilePolicy.forProfile(DeploymentProfile.production),
        same(DeploymentProfilePolicy.production),
      );
    });
  });
}
