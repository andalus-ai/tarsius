import 'package:flutter/material.dart';

enum StatusTone { ok, warn, error, neutral }

Color toneColor(BuildContext context, StatusTone tone) => switch (tone) {
      StatusTone.ok => Colors.green.shade600,
      StatusTone.warn => Colors.amber.shade700,
      StatusTone.error => Colors.red.shade600,
      StatusTone.neutral => Theme.of(context).colorScheme.onSurfaceVariant,
    };

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.label, required this.tone, this.tooltip});

  final String label;
  final StatusTone tone;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final color = toneColor(context, tone);
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: .5)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color)),
      ]),
    );
    return tooltip == null ? badge : Tooltip(message: tooltip!, child: badge);
  }
}
