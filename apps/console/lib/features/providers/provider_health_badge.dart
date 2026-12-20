import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ProviderHealthBadge extends ConsumerWidget {
  const ProviderHealthBadge({super.key, required this.providerId});
  final String providerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final health = ref.watch(providerHealthProvider(providerId));
    return health.when(
      skipLoadingOnReload: true,
      loading: () =>
          const StatusBadge(label: 'checking', tone: StatusTone.neutral),
      error: (e, _) =>
          StatusBadge(label: 'error', tone: StatusTone.error, tooltip: '$e'),
      data: (s) => switch (s.state) {
        HealthState.up => StatusBadge(
          label: s.latency == null
              ? 'up'
              : 'up · ${s.latency!.inMilliseconds} ms',
          tone: StatusTone.ok,
        ),
        HealthState.down => StatusBadge(
          label: 'down',
          tone: StatusTone.error,
          tooltip: s.message,
        ),
        HealthState.unknown => const StatusBadge(
          label: 'unknown',
          tone: StatusTone.neutral,
        ),
      },
    );
  }
}
