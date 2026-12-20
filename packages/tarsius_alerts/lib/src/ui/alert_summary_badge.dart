import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/alerts_state.dart';

/// Bell with the number of active incidents; tint follows the worst severity.
class AlertSummaryBadge extends ConsumerWidget {
  const AlertSummaryBadge({super.key, this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(alertCountsProvider);
    final tone = c.critical > 0
        ? StatusTone.error
        : c.warning > 0
        ? StatusTone.warn
        : StatusTone.neutral;
    final color = toneColor(context, tone);
    return IconButton(
      tooltip: c.total == 0
          ? 'No active incidents'
          : '${c.critical} critical, ${c.warning} warning, ${c.info} info',
      onPressed: onTap,
      icon: Badge(
        isLabelVisible: c.total > 0,
        label: Text('${c.total}'),
        backgroundColor: color,
        child: Icon(
          c.total == 0 ? Icons.notifications_none : Icons.notifications_active,
          color: c.total == 0 ? null : color,
        ),
      ),
    );
  }
}
