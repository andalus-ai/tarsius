import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/user_directory.dart';
import '../../state/audit_state.dart';
import '../../state/auth_state.dart';
import 'user_editor_dialog.dart';

class UsersTab extends ConsumerStatefulWidget {
  const UsersTab({super.key, required this.directory});
  final UserDirectory directory;

  @override
  ConsumerState<UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends ConsumerState<UsersTab> {
  late Future<List<UserSummary>> _users = widget.directory.list();

  void _reload() => setState(() => _users = widget.directory.list());

  Future<void> _run(
    Future<void> Function() action,
    String auditAction,
    String target,
  ) async {
    try {
      await action();
      ref.read(auditProvider.notifier).record(auditAction, target: target);
      _reload();
    } on AuthException catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final apps = ref.watch(knownApplicationsProvider);
    final me = ref.watch(principalProvider)?.id;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Add user'),
        onPressed: () async {
          final r = await showUserEditor(context, applications: apps);
          if (r == null) return;
          await _run(
            () => widget.directory
                .create(
                  username: r.username,
                  displayName: r.displayName,
                  password: r.password,
                  assignments: r.assignments,
                )
                .then((_) {}),
            'user.created',
            r.username.trim().toLowerCase(),
          );
        },
      ),
      body: FutureBuilder<List<UserSummary>>(
        future: _users,
        builder: (context, snap) {
          if (snap.hasError)
            return ErrorView(message: '${snap.error}', onRetry: _reload);
          final users = snap.data;
          if (users == null) return const LoadingView();
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            itemCount: users.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final u = users[i];
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text(
                      u.displayName.isEmpty
                          ? '?'
                          : u.displayName[0].toUpperCase(),
                    ),
                  ),
                  title: Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${u.displayName} (${u.username})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (u.id == me) ...[
                        const SizedBox(width: 8),
                        const StatusBadge(
                          label: 'you',
                          tone: StatusTone.neutral,
                        ),
                      ],
                      if (u.disabled) ...[
                        const SizedBox(width: 8),
                        const StatusBadge(
                          label: 'disabled',
                          tone: StatusTone.warn,
                        ),
                      ],
                    ],
                  ),
                  subtitle: Text(
                    u.assignments.map((a) => a.describe()).join('  •  '),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Edit',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () async {
                          final r = await showUserEditor(
                            context,
                            existing: u,
                            applications: apps,
                          );
                          if (r == null) return;
                          await _run(
                            () => widget.directory
                                .update(
                                  u.id,
                                  displayName: r.displayName,
                                  assignments: r.assignments,
                                  disabled: r.disabled,
                                )
                                .then((_) {}),
                            'user.updated',
                            u.username,
                          );
                        },
                      ),
                      IconButton(
                        tooltip: 'Reset password',
                        icon: const Icon(Icons.key_outlined),
                        onPressed: () async {
                          final pw = await showPasswordReset(
                            context,
                            u.username,
                          );
                          if (pw == null) return;
                          await _run(
                            () => widget.directory.setPassword(u.id, pw),
                            'user.password_reset',
                            u.username,
                          );
                        },
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: u.id == me
                            ? null
                            : () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (_) => AlertDialog(
                                    title: Text('Delete ${u.username}?'),
                                    content: const Text(
                                      'This cannot be undone.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(context, false),
                                        child: const Text('Cancel'),
                                      ),
                                      FilledButton(
                                        onPressed: () =>
                                            Navigator.pop(context, true),
                                        child: const Text('Delete'),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true)
                                  await _run(
                                    () => widget.directory.delete(u.id),
                                    'user.deleted',
                                    u.username,
                                  );
                              },
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
