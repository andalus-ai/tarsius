import 'package:flutter/material.dart';

import 'formatters.dart';
import 'status_badge.dart';

class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.value,
    this.unit = '',
    this.tone = StatusTone.neutral,
    this.caption,
  });

  final double value;
  final String unit;
  final StatusTone tone;

  /// Small line under the value, e.g. a trend versus the start of the window.
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = tone == StatusTone.neutral
        ? scheme.onSurface
        : toneColor(context, tone);
    return Semantics(
      label:
          '${formatValue(value, unit)}${caption == null ? '' : ', $caption'}',
      excludeSemantics: true,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatValue(value, unit),
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            if (caption != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  caption!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
