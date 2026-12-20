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
    return Row(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.autorenew, size: 18),
      const SizedBox(width: 6),
      DropdownButton<Duration>(
        value: _options.any((o) => o.$2 == interval) ? interval : Duration.zero,
        underline: const SizedBox.shrink(),
        items: [
          for (final o in _options) DropdownMenuItem(value: o.$2, child: Text(o.$1)),
        ],
        onChanged: (d) => d == null ? null : ref.read(refreshIntervalProvider.notifier).set(d),
      ),
      IconButton(
        tooltip: 'Refresh now',
        icon: const Icon(Icons.refresh),
        onPressed: () => ref.read(refreshTickProvider.notifier).bump(),
      ),
    ]);
  }
}
