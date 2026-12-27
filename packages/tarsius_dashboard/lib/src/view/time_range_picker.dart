import 'package:tarsius_ui/tarsius_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/ui_prefs_state.dart';

String timeRangeLabel(Duration? range) =>
    range == null ? 'Panel default' : 'Last ${formatWindow(range)}';

/// Dashboard-wide time range chip. Stat, gauge and status panels keep their
/// own short windows (they show the current value); charts and lists follow it.
class TimeRangePicker extends ConsumerWidget {
  const TimeRangePicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = ref.watch(timeRangeProvider);
    return PopupMenuButton<Duration>(
      tooltip: 'Time range for charts and lists',
      initialValue: range ?? Duration.zero,
      // Duration.zero stands for "no override": PopupMenuButton ignores null values.
      onSelected: (d) => ref
          .read(timeRangeProvider.notifier)
          .set(d == Duration.zero ? null : d),
      itemBuilder: (_) => [
        const PopupMenuItem(value: Duration.zero, child: Text('Panel default')),
        for (final d in timeRangeChoices)
          PopupMenuItem(value: d, child: Text('Last ${formatWindow(d)}')),
      ],
      child: Chip(
        avatar: const Icon(Icons.schedule, size: 18),
        label: Text(timeRangeLabel(range)),
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}
