/// Identifies what is being observed: organization → application → environment.
/// Every dashboard, query and KPI is evaluated inside one scope.
class AopScope {
  const AopScope({
    required this.organizationId,
    required this.applicationId,
    required this.environmentId,
  });

  final String organizationId;
  final String applicationId;
  final String environmentId;

  AopScope copyWith({
    String? organizationId,
    String? applicationId,
    String? environmentId,
  }) =>
      AopScope(
        organizationId: organizationId ?? this.organizationId,
        applicationId: applicationId ?? this.applicationId,
        environmentId: environmentId ?? this.environmentId,
      );

  Map<String, String> toJson() => {
        'organizationId': organizationId,
        'applicationId': applicationId,
        'environmentId': environmentId,
      };

  factory AopScope.fromJson(Map<String, dynamic> json) => AopScope(
        organizationId: json['organizationId'] as String,
        applicationId: json['applicationId'] as String,
        environmentId: json['environmentId'] as String,
      );

  @override
  bool operator ==(Object other) =>
      other is AopScope &&
      other.organizationId == organizationId &&
      other.applicationId == applicationId &&
      other.environmentId == environmentId;

  @override
  int get hashCode => Object.hash(organizationId, applicationId, environmentId);

  @override
  String toString() => '$organizationId/$applicationId/$environmentId';
}
