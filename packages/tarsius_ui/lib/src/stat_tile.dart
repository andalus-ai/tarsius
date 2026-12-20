import 'package:flutter/material.dart';

import 'formatters.dart';
import 'status_badge.dart';

class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.value,
    this.unit = '',
    this.tone = StatusTone.neutral,
  });

  final double value;
  final String unit;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final color = tone == StatusTone.neutral
        ? Theme.of(context).colorScheme.onSurface
        : toneColor(context, tone);
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(formatValue(value, unit),
            style: Theme.of(context)
                .textTheme
                .displaySmall
                ?.copyWith(color: color, fontWeight: FontWeight.w600)),
      ),
    );
  }
}
