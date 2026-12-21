import 'package:tarsius_core/tarsius_core.dart';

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
