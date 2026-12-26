import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'tarsius_embed_config.dart';
import 'tarsius_embedded_host.dart';

/// A complete dashboard inside any Flutter layout. Needs bounded height.
class TarsiusEmbeddedDashboard extends StatelessWidget {
  const TarsiusEmbeddedDashboard({
    super.key,
    required this.config,
    this.dashboardId,
    this.showToolbar = false,
  });

  final TarsiusEmbedConfig config;

  /// Dashboard to show; defaults to the first one available for the scope.
  final String? dashboardId;
  final bool showToolbar;

  @override
  Widget build(BuildContext context) => TarsiusEmbeddedHost(
    config: config,
    child: _Body(dashboardId: dashboardId, showToolbar: showToolbar),
  );
}

class _Body extends ConsumerWidget {
  const _Body({required this.dashboardId, required this.showToolbar});
  final String? dashboardId;
  final bool showToolbar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(dashboardsProvider);
    final match = all.where((d) => dashboardId == null || d.id == dashboardId);
    if (match.isEmpty) {
      return const EmptyView(message: 'Dashboard not found for this scope');
    }
    return Column(
      children: [
        if (showToolbar)
          const Align(
            alignment: Alignment.centerRight,
            child: RefreshControls(),
          ),
        Expanded(child: DashboardView(definition: match.first)),
      ],
    );
  }
}
