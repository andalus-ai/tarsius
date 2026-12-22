/// A business/operational fact emitted by an application (workflow finished,
/// approval requested, milestone reached). The observability platform consumes
/// these; the originating application stays the source of truth.
class OperationalEvent {
  const OperationalEvent({
    required this.id,
    required this.type,
    required this.applicationId,
    required this.environmentId,
    required this.occurredAt,
    this.subjectType,
    this.subjectId,
    this.attributes = const {},
  });

  final String id;

  /// Dotted type such as `workflow.execution.completed`.
  final String type;
  final String applicationId;
  final String environmentId;
  final DateTime occurredAt;
  final String? subjectType;
  final String? subjectId;
  final Map<String, Object?> attributes;

  String? attr(String key) => attributes[key]?.toString();

  double? numAttr(String key) {
    final v = attributes[key];
    if (v is num) return v.toDouble();
    return v == null ? null : double.tryParse('$v');
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'eventType': type,
        'applicationId': applicationId,
        'environmentId': environmentId,
        'occurredAt': occurredAt.toUtc().toIso8601String(),
        if (subjectType != null || subjectId != null)
          'subject': {'type': subjectType, 'id': subjectId},
        'attributes': attributes,
      };

  factory OperationalEvent.fromJson(Map<String, dynamic> j) {
    final subject = j['subject'] as Map?;
    return OperationalEvent(
      id: (j['id'] as String?) ?? '${DateTime.now().microsecondsSinceEpoch}',
      type: j['eventType'] as String,
      applicationId: j['applicationId'] as String,
      environmentId: j['environmentId'] as String,
      occurredAt: DateTime.parse(j['occurredAt'] as String),
      subjectType: subject?['type'] as String?,
      subjectId: subject?['id'] as String?,
      attributes:
          Map<String, Object?>.from((j['attributes'] as Map?) ?? const {}),
    );
  }
}
