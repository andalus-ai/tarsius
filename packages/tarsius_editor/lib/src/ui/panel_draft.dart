import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter/widgets.dart';

/// Mutable form state for the panel editor: controllers, selections, field
/// visibility per panel type, and conversion to a validated [PanelDefinition].
class PanelDraft {
  PanelDraft(this.initial) {
    load(initial);
  }

  final PanelDefinition initial;

  late PanelType type;
  late int colSpan;
  late String target;
  late Duration window;
  late Duration step;

  final title = TextEditingController();
  final unit = TextEditingController();
  final expression = TextEditingController();
  final min = TextEditingController();
  final max = TextEditingController();
  final warn = TextEditingController();
  final error = TextEditingController();
  final height = TextEditingController();
  final limit = TextEditingController();

  static String _fmt(double? v) => v == null
      ? ''
      : (v == v.roundToDouble() ? v.toInt().toString() : v.toString());

  void load(PanelDefinition p) {
    type = p.type;
    title.text = p.title;
    unit.text = p.unit;
    expression.text = p.query?.expression ?? '';
    min.text = _fmt(p.min);
    max.text = _fmt(p.max);
    warn.text = _fmt(p.warnAt);
    error.text = _fmt(p.errorAt);
    height.text = _fmt(p.height);
    limit.text = '${p.query?.limit ?? 100}';
    colSpan = p.colSpan.clamp(1, 12).toInt();
    window = p.query?.window ?? const Duration(hours: 1);
    step = p.query?.step ?? const Duration(seconds: 30);
    target = p.query?.providerId ?? '@${kindFor(p.type).name}';
  }

  bool get hasUnit => const {
    PanelType.timeSeries,
    PanelType.stat,
    PanelType.gauge,
  }.contains(type);
  bool get hasMax => type == PanelType.timeSeries || type == PanelType.gauge;
  bool get hasMin => type == PanelType.gauge;
  bool get hasThresholds => type == PanelType.stat || type == PanelType.gauge;
  bool get hasLimit => const {
    PanelType.logStream,
    PanelType.traceList,
    PanelType.eventStream,
  }.contains(type);
  bool get hasStep => kindFor(type) == SignalKind.metrics;
  bool get hasProvider => type != PanelType.eventStream;

  /// Switching to a different signal kind restarts from that type's defaults,
  /// because e.g. a PromQL expression is meaningless as a LogQL selector.
  void changeType(PanelType t) {
    final sameKind = kindFor(t) == kindFor(type);
    if (sameKind) {
      type = t;
      return;
    }
    final defaults = defaultPanelFor(t, id: initial.id);
    final keepTitle = title.text.trim();
    load(keepTitle.isEmpty ? defaults : defaults.copyWith(title: keepTitle));
  }

  /// Returns null and fills [errors] when the draft is invalid.
  PanelDefinition? build(List<String> errors) {
    double? number(TextEditingController c, String label, bool used) {
      final t = c.text.trim();
      if (!used || t.isEmpty) return null;
      final v = double.tryParse(t);
      if (v == null) errors.add('$label must be a number.');
      return v;
    }

    final parsedLimit = int.tryParse(limit.text.trim());
    if (hasLimit && parsedLimit == null)
      errors.add('Max rows must be a whole number.');
    final panel = PanelDefinition(
      id: initial.id,
      title: title.text.trim(),
      type: type,
      colSpan: colSpan,
      height: number(height, 'Height', true) ?? initial.height,
      unit: hasUnit ? unit.text.trim() : '',
      min: number(min, 'Min', hasMin),
      max: number(max, 'Max', hasMax),
      warnAt: number(warn, 'Warn threshold', hasThresholds),
      errorAt: number(error, 'Error threshold', hasThresholds),
      query: QuerySpec(
        kind: kindFor(type),
        expression: expression.text.trim(),
        providerId: !hasProvider || target.startsWith('@') ? null : target,
        window: window,
        step: step,
        limit: hasLimit ? (parsedLimit ?? 100) : initial.query?.limit ?? 100,
      ),
    );
    errors.addAll(validatePanel(panel));
    return errors.isEmpty ? panel : null;
  }

  void dispose() {
    for (final c in [
      title,
      unit,
      expression,
      min,
      max,
      warn,
      error,
      height,
      limit,
    ]) {
      c.dispose();
    }
  }
}
