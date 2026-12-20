import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/audit_state.dart';

class AuditTab extends ConsumerStatefulWidget {
  const AuditTab({super.key});

  @override
  ConsumerState<AuditTab> createState() => _AuditTabState();
}

class _AuditTabState extends ConsumerState<AuditTab> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(auditProvider);
    final q = _filter.toLowerCase();
    final events = all
        .where(
          (e) =>
              q.isEmpty ||
              '${e.actor} ${e.action} ${e.target ?? ''} ${e.detail ?? ''}'
                  .toLowerCase()
                  .contains(q),
        )
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            onChanged: (v) => setState(() => _filter = v),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: 'Filter by actor, action or target',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ),
        Expanded(
          child: events.isEmpty
              ? const EmptyView(message: 'No audit events')
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: events.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final e = events[i];
                    final failed = e.action.contains('failed');
                    return ListTile(
                      dense: true,
                      leading: Icon(
                        failed ? Icons.gpp_bad_outlined : Icons.history,
                        size: 20,
                        color: failed
                            ? Theme.of(context).colorScheme.error
                            : null,
                      ),
                      title: Text(
                        '${e.action}${e.target == null ? '' : ' → ${e.target}'}',
                      ),
                      subtitle: Text(
                        '${e.actor}${e.detail == null ? '' : ' · ${e.detail}'}',
                      ),
                      trailing: Text(
                        '${e.at.toLocal().toString().substring(0, 19)}',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
