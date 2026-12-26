import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'tarsius_embed_config.dart';
import 'tarsius_embedded_host.dart';

/// A single panel (e.g. a service-health strip) sized by [PanelDefinition.height].
class TarsiusEmbeddedPanel extends StatelessWidget {
  const TarsiusEmbeddedPanel({
    super.key,
    required this.config,
    required this.panel,
  });

  final TarsiusEmbedConfig config;
  final PanelDefinition panel;

  @override
  Widget build(BuildContext context) => TarsiusEmbeddedHost(
    config: config,
    child: SizedBox(
      height: panel.height,
      child: Consumer(
        builder: (context, ref, _) {
          final builder = ref.watch(panelBuildersProvider)[panel.type];
          return builder?.call(context, panel) ??
              const EmptyView(message: 'Unsupported panel type');
        },
      ),
    ),
  );
}
