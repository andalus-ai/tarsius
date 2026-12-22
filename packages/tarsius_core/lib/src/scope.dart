/// Identifies what is being observed: organization → application → environment.
/// Every dashboard, query and KPI is evaluated inside one scope.
class TarsiusScope {
  const TarsiusScope({
    required this.organizationId,
    required this.applicationId,
    required this.environmentId,
  });

  final String organizationId;
  final String applicationId;
  final String environmentId;

  TarsiusScope copyWith({
    String? organizationId,
    String? applicationId,
    String? environmentId,
  }) =>
      TarsiusScope(
        organizationId: organizationId ?? this.organizationId,
        applicationId: applicationId ?? this.applicationId,
        environmentId: environmentId ?? this.environmentId,
      );

  Map<String, String> toJson() => {
        'organizationId': organizationId,
        'applicationId': applicationId,
        'environmentId': environmentId,
      };

  factory TarsiusScope.fromJson(Map<String, dynamic> json) => TarsiusScope(
        organizationId: json['organizationId'] as String,
        applicationId: json['applicationId'] as String,
        environmentId: json['environmentId'] as String,
      );

  @override
  bool operator ==(Object other) =>
      other is TarsiusScope &&
      other.organizationId == organizationId &&
      other.applicationId == applicationId &&
      other.environmentId == environmentId;

  @override
  int get hashCode => Object.hash(organizationId, applicationId, environmentId);

  @override
  String toString() => '$organizationId/$applicationId/$environmentId';
}
