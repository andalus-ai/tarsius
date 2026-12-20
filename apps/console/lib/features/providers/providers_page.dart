import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'add_provider_dialog.dart';
import 'provider_health_badge.dart';

class ProvidersPage extends ConsumerWidget {
  const ProvidersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final configs = ref.watch(providerConfigsProvider);
    final notifier = ref.read(providerConfigsProvider.notifier);
    final canManage = ref
        .watch(accessCheckerProvider)
        .canAnywhere(Permission.providersManage);
    return Scaffold(
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => showAddProviderDialog(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Add provider'),
            )
          : null,
      body: configs.isEmpty
          ? const EmptyView(
              message: 'No providers. Add Prometheus, Loki or Tempo.',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: configs.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final c = configs[i];
                return Card(
                  child: ListTile(
                    leading: Icon(switch (c.type) {
                      ProviderType.prometheus => Icons.speed,
                      ProviderType.loki => Icons.subject,
                      ProviderType.tempo => Icons.account_tree,
                      ProviderType.events => Icons.event_note,
                      ProviderType.simulated => Icons.science,
                    }),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(c.name, overflow: TextOverflow.ellipsis),
                        ),
                        if (i == 0) ...[
                          const SizedBox(width: 8),
                          const StatusBadge(
                            label: 'primary',
                            tone: StatusTone.neutral,
                          ),
                        ],
                      ],
                    ),
                    subtitle: Text(
                      '${c.type.label} · ${c.type.capabilities.map((e) => e.name).join(', ')}'
                      '${c.baseUrl.isEmpty ? '' : ' · ${c.baseUrl}'}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ProviderHealthBadge(providerId: c.id),
                        if (canManage)
                          PopupMenuButton<String>(
                            onSelected: (v) => switch (v) {
                              'primary' => notifier.makePrimary(c.id),
                              'edit' => showAddProviderDialog(
                                context,
                                ref,
                                existing: c,
                              ),
                              _ => notifier.remove(c.id),
                            },
                            itemBuilder: (_) => [
                              if (c.baseUrl.isNotEmpty)
                                const PopupMenuItem(
                                  value: 'edit',
                                  child: Text('Edit…'),
                                ),
                              if (i != 0)
                                const PopupMenuItem(
                                  value: 'primary',
                                  child: Text('Make primary'),
                                ),
                              const PopupMenuItem(
                                value: 'remove',
                                child: Text('Remove'),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
