import 'package:tarsius_alerting/tarsius_alerting.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';

StatusTone severityTone(AlertSeverity s) => switch (s) {
  AlertSeverity.critical => StatusTone.error,
  AlertSeverity.warning => StatusTone.warn,
  AlertSeverity.info => StatusTone.neutral,
};

class SeverityBadge extends StatelessWidget {
  const SeverityBadge({super.key, required this.severity});
  final AlertSeverity severity;

  @override
  Widget build(BuildContext context) =>
      StatusBadge(label: severity.name, tone: severityTone(severity));
}

String formatSpan(Duration d) {
  if (d.inSeconds < 60) return '${d.inSeconds}s';
  if (d.inMinutes < 60) return '${d.inMinutes}m ${d.inSeconds % 60}s';
  return '${d.inHours}h ${d.inMinutes % 60}m';
}
