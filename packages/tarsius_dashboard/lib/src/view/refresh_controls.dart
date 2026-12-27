import 'package:tarsius_ui/tarsius_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/refresh_state.dart';

class RefreshControls extends ConsumerWidget {
  const RefreshControls({super.key});

  static const _options = <(String, Duration)>[
    ('Off', Duration.zero),
    ('5s', Duration(seconds: 5)),
    ('15s', Duration(seconds: 15)),
    ('30s', Duration(seconds: 30)),
    ('1m', Duration(minutes: 1)),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final interval = ref.watch(refreshIntervalProvider);
    final updated = ref.watch(refreshedAtProvider);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: 'Auto-refresh interval',
          child: DropdownButton<Duration>(
            value: _options.any((o) => o.$2 == interval)
                ? interval
                : Duration.zero,
            underline: const SizedBox.shrink(),
            icon: const Icon(Icons.autorenew, size: 18),
            items: [
              for (final o in _options)
                DropdownMenuItem(
                  value: o.$2,
                  child: Text(
                    o.$2 == Duration.zero
                        ? 'Auto-refresh off'
                        : 'Every ${o.$1}',
                  ),
                ),
            ],
            onChanged: (d) => d == null
                ? null
                : ref.read(refreshIntervalProvider.notifier).set(d),
          ),
        ),
        IconButton(
          tooltip: 'Refresh now',
          icon: const Icon(Icons.refresh),
          onPressed: () => ref.read(refreshTickProvider.notifier).bump(),
        ),
        Text(
          'Updated ${formatClock(updated)}',
          style: Theme.of(context).textTheme.labelSmall,
        ),
      ],
    );
  }
}
