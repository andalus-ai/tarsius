class AuditEvent {
  const AuditEvent({
    required this.at,
    required this.actor,
    required this.action,
    this.target,
    this.detail,
  });

  final DateTime at;

  /// Principal id, or the attempted username for failed sign-ins.
  final String actor;

  /// Dotted verb such as `dashboard.updated` or `auth.sign_in_failed`.
  final String action;
  final String? target;
  final String? detail;

  Map<String, dynamic> toJson() => {
        'at': at.toUtc().toIso8601String(),
        'actor': actor,
        'action': action,
        if (target != null) 'target': target,
        if (detail != null) 'detail': detail,
      };

  factory AuditEvent.fromJson(Map<String, dynamic> j) => AuditEvent(
        at: DateTime.parse(j['at'] as String),
        actor: j['actor'] as String,
        action: j['action'] as String,
        target: j['target'] as String?,
        detail: j['detail'] as String?,
      );
}
