import 'dashboard_model.dart';

/// Application-specific operational monitoring (Gamelan, Syirkah, …).
/// Extensions are declarative: they contribute dashboards only, never code
/// that runs inside the observability core.
abstract interface class MonitoringExtension {
  String get id;
  String get name;

  /// The application this extension belongs to (matches `TarsiusScope.applicationId`).
  String get applicationId;

  List<DashboardDefinition> dashboards();
}
