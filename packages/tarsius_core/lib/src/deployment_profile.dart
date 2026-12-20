/// Deployment profiles describe security and operational expectations.
///
/// This is a policy contract only: package composition remains the
/// responsibility of the host application (console, embed, or server).
enum DeploymentProfile { demo, production }

enum AuthenticationMode { disabled, local, remote }

enum PersistenceMode { ephemeral, local, remote }

enum TelemetryMode { simulated, direct, gateway }

/// Concrete capabilities supplied by the host during bootstrap.
class DeploymentCapabilities {
  const DeploymentCapabilities({
    required this.authentication,
    required this.persistence,
    required this.telemetry,
    this.tlsEnabled = false,
    this.secretsManagedExternally = false,
    this.serverSideAuthorization = false,
    this.auditExportEnabled = false,
  });

  final AuthenticationMode authentication;
  final PersistenceMode persistence;
  final TelemetryMode telemetry;
  final bool tlsEnabled;
  final bool secretsManagedExternally;
  final bool serverSideAuthorization;
  final bool auditExportEnabled;
}

/// A profile's immutable deployment requirements and safe defaults.
class DeploymentProfilePolicy {
  const DeploymentProfilePolicy({
    required this.profile,
    required this.authentication,
    required this.persistence,
    required this.telemetry,
    required this.requireTls,
    required this.requireExternalSecrets,
    required this.requireServerSideAuthorization,
    required this.requireAuditExport,
    required this.allowDataReset,
  });

  final DeploymentProfile profile;
  final AuthenticationMode authentication;
  final PersistenceMode persistence;
  final TelemetryMode telemetry;
  final bool requireTls;
  final bool requireExternalSecrets;
  final bool requireServerSideAuthorization;
  final bool requireAuditExport;
  final bool allowDataReset;

  static const demo = DeploymentProfilePolicy(
    profile: DeploymentProfile.demo,
    authentication: AuthenticationMode.local,
    persistence: PersistenceMode.local,
    telemetry: TelemetryMode.simulated,
    requireTls: false,
    requireExternalSecrets: false,
    requireServerSideAuthorization: false,
    requireAuditExport: false,
    allowDataReset: true,
  );

  static const production = DeploymentProfilePolicy(
    profile: DeploymentProfile.production,
    authentication: AuthenticationMode.remote,
    persistence: PersistenceMode.remote,
    telemetry: TelemetryMode.gateway,
    requireTls: true,
    requireExternalSecrets: true,
    requireServerSideAuthorization: true,
    requireAuditExport: true,
    allowDataReset: false,
  );

  static DeploymentProfilePolicy forProfile(DeploymentProfile profile) =>
      switch (profile) {
        DeploymentProfile.demo => demo,
        DeploymentProfile.production => production,
      };

  /// Returns all policy violations so startup can report them together.
  ///
  /// Production is deliberately fail-closed: local auth/storage, simulated
  /// telemetry, direct browser-to-backend access, and missing operational
  /// controls are not accepted as production configuration.
  List<String> validate(DeploymentCapabilities capabilities) {
    final errors = <String>[];

    if (profile == DeploymentProfile.demo) {
      if (capabilities.telemetry != TelemetryMode.simulated) {
        errors.add('Demo profile requires simulated telemetry.');
      }
      if (capabilities.authentication == AuthenticationMode.disabled) {
        errors.add('Demo profile requires authentication to remain enabled.');
      }
      return errors;
    }

    if (capabilities.authentication != authentication) {
      errors.add('Production requires remote authentication.');
    }
    if (capabilities.persistence != persistence) {
      errors.add('Production requires remote persistent storage.');
    }
    if (capabilities.telemetry != telemetry) {
      errors.add('Production telemetry must be routed through a gateway.');
    }
    if (requireTls && !capabilities.tlsEnabled) {
      errors.add('Production requires TLS for external connections.');
    }
    if (requireExternalSecrets && !capabilities.secretsManagedExternally) {
      errors.add('Production requires an external secret manager.');
    }
    if (requireServerSideAuthorization &&
        !capabilities.serverSideAuthorization) {
      errors.add('Production requires server-side authorization.');
    }
    if (requireAuditExport && !capabilities.auditExportEnabled) {
      errors.add('Production requires audit export/retention.');
    }
    return errors;
  }
}
