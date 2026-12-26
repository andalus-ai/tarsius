import 'queries.dart';

enum PanelType {
  timeSeries,
  stat,
  gauge,
  logStream,
  traceList,
  serviceStatus,
  eventStream
}

class PanelDefinition {
  const PanelDefinition({
    required this.id,
    required this.title,
    required this.type,
    this.query,
    this.colSpan = 6,
    this.height = 240,
    this.unit = '',
    this.min,
    this.max,
    this.warnAt,
    this.errorAt,
  });

  final String id;
  final String title;
  final PanelType type;
  final QuerySpec? query;

  /// Width in a 12-column grid (1–12).
  final int colSpan;
  final double height;

  /// Display unit: free text, or `percentunit` for 0..1 ratios shown as %.
  final String unit;
  final double? min;
  final double? max;
  final double? warnAt;
  final double? errorAt;

  /// Does not clear nullable fields; build a new [PanelDefinition] to unset them.
  PanelDefinition copyWith({
    String? id,
    String? title,
    PanelType? type,
    QuerySpec? query,
    int? colSpan,
    double? height,
    String? unit,
    double? min,
    double? max,
    double? warnAt,
    double? errorAt,
  }) =>
      PanelDefinition(
        id: id ?? this.id,
        title: title ?? this.title,
        type: type ?? this.type,
        query: query ?? this.query,
        colSpan: colSpan ?? this.colSpan,
        height: height ?? this.height,
        unit: unit ?? this.unit,
        min: min ?? this.min,
        max: max ?? this.max,
        warnAt: warnAt ?? this.warnAt,
        errorAt: errorAt ?? this.errorAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'type': type.name,
        if (query != null) 'query': query!.toJson(),
        'colSpan': colSpan,
        'height': height,
        'unit': unit,
        if (min != null) 'min': min,
        if (max != null) 'max': max,
        if (warnAt != null) 'warnAt': warnAt,
        if (errorAt != null) 'errorAt': errorAt,
      };

  factory PanelDefinition.fromJson(Map<String, dynamic> j) => PanelDefinition(
        id: j['id'] as String,
        title: j['title'] as String,
        type: PanelType.values.byName(j['type'] as String),
        query: j['query'] == null
            ? null
            : QuerySpec.fromJson(Map<String, dynamic>.from(j['query'] as Map)),
        colSpan: (j['colSpan'] as num?)?.toInt() ?? 6,
        height: (j['height'] as num?)?.toDouble() ?? 240,
        unit: (j['unit'] as String?) ?? '',
        min: (j['min'] as num?)?.toDouble(),
        max: (j['max'] as num?)?.toDouble(),
        warnAt: (j['warnAt'] as num?)?.toDouble(),
        errorAt: (j['errorAt'] as num?)?.toDouble(),
      );
}

class DashboardDefinition {
  const DashboardDefinition({
    required this.id,
    required this.name,
    this.description = '',
    required this.panels,
    this.readOnly = false,
    this.presetId,
    this.presetVersion,
    this.presetBaselinePanels = const [],
  });

  final String id;
  final String name;
  final String description;
  final List<PanelDefinition> panels;

  /// True for dashboards contributed by a [MonitoringExtension].
  final bool readOnly;

  /// Catalog origin for an installed preset; null for ordinary dashboards.
  final String? presetId;
  final int? presetVersion;

  /// Last installed catalog panel definitions, used for safe three-way upgrades.
  final List<PanelDefinition> presetBaselinePanels;

  DashboardDefinition copyWith({
    String? id,
    String? name,
    String? description,
    List<PanelDefinition>? panels,
    bool? readOnly,
    String? presetId,
    int? presetVersion,
    List<PanelDefinition>? presetBaselinePanels,
  }) =>
      DashboardDefinition(
        id: id ?? this.id,
        name: name ?? this.name,
        description: description ?? this.description,
        panels: panels ?? this.panels,
        readOnly: readOnly ?? this.readOnly,
        presetId: presetId ?? this.presetId,
        presetVersion: presetVersion ?? this.presetVersion,
        presetBaselinePanels: presetBaselinePanels ?? this.presetBaselinePanels,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'panels': panels.map((p) => p.toJson()).toList(),
        if (presetId != null) 'presetId': presetId,
        if (presetVersion != null) 'presetVersion': presetVersion,
        if (presetBaselinePanels.isNotEmpty)
          'presetBaselinePanels': presetBaselinePanels.map((p) => p.toJson()).toList(),
      };

  factory DashboardDefinition.fromJson(Map<String, dynamic> j) =>
      DashboardDefinition(
        id: j['id'] as String,
        name: j['name'] as String,
        description: (j['description'] as String?) ?? '',
        panels: (j['panels'] as List)
            .map((e) =>
                PanelDefinition.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        presetId: j['presetId'] as String?,
        presetVersion: (j['presetVersion'] as num?)?.toInt(),
        presetBaselinePanels: (j['presetBaselinePanels'] as List? ?? const [])
            .map((e) => PanelDefinition.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}
