import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter/material.dart';

import '../../providers/local_auth_provider.dart';
import '../../providers/user_directory.dart';

typedef UserEdit = ({
  String username,
  String displayName,
  String password,
  List<RoleAssignment> assignments,
  bool disabled,
});

const _environments = ['development', 'staging', 'production'];

/// Create (existing == null) or edit a user. Returns null when cancelled.
Future<UserEdit?> showUserEditor(
  BuildContext context, {
  UserSummary? existing,
  required List<String> applications,
}) {
  final username = TextEditingController(text: existing?.username ?? '');
  final name = TextEditingController(text: existing?.displayName ?? '');
  final password = TextEditingController();
  var disabled = existing?.disabled ?? false;
  final rows = <RoleAssignment>[...?existing?.assignments];
  if (rows.isEmpty) rows.add(const RoleAssignment(roleId: 'viewer'));
  String? error;

  return showDialog<UserEdit>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(
          existing == null ? 'New user' : 'Edit ${existing.username}',
        ),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: username,
                  enabled: existing == null,
                  decoration: const InputDecoration(labelText: 'Username'),
                ),
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Display name'),
                ),
                if (existing == null)
                  TextField(
                    controller: password,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText:
                          'Initial password (min ${LocalAuthProvider.minPasswordLength} characters)',
                    ),
                  ),
                if (existing != null)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Account disabled'),
                    value: disabled,
                    onChanged: (v) => setState(() => disabled = v),
                  ),
                const SizedBox(height: 16),
                Text('Roles', style: Theme.of(context).textTheme.titleSmall),
                for (var i = 0; i < rows.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<String>(
                            value: rows[i].roleId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Role',
                              isDense: true,
                            ),
                            items: [
                              for (final r in BuiltInRoles.all)
                                DropdownMenuItem(
                                  value: r.id,
                                  child: Text(
                                    r.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) => setState(
                              () => rows[i] = RoleAssignment(
                                roleId: v ?? rows[i].roleId,
                                applicationId: rows[i].applicationId,
                                environmentId: rows[i].environmentId,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<String?>(
                            value: rows[i].applicationId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Application',
                              isDense: true,
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: null,
                                child: Text('All'),
                              ),
                              for (final a in applications)
                                DropdownMenuItem(value: a, child: Text(a)),
                            ],
                            onChanged: (v) => setState(
                              () => rows[i] = RoleAssignment(
                                roleId: rows[i].roleId,
                                applicationId: v,
                                environmentId: rows[i].environmentId,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<String?>(
                            value: rows[i].environmentId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Environment',
                              isDense: true,
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: null,
                                child: Text('All'),
                              ),
                              for (final e in _environments)
                                DropdownMenuItem(value: e, child: Text(e)),
                            ],
                            onChanged: (v) => setState(
                              () => rows[i] = RoleAssignment(
                                roleId: rows[i].roleId,
                                applicationId: rows[i].applicationId,
                                environmentId: v,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove',
                          icon: const Icon(Icons.close),
                          onPressed: rows.length > 1
                              ? () => setState(() => rows.removeAt(i))
                              : null,
                        ),
                      ],
                    ),
                  ),
                TextButton.icon(
                  onPressed: () => setState(
                    () => rows.add(const RoleAssignment(roleId: 'viewer')),
                  ),
                  icon: const Icon(Icons.add),
                  label: const Text('Add role'),
                ),
                Text(
                  'Providers, users, audit and data reset need an assignment for All applications and All environments.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (existing == null && username.text.trim().isEmpty) {
                setState(() => error = 'Username is required.');
                return;
              }
              Navigator.pop(context, (
                username: username.text,
                displayName: name.text,
                password: password.text,
                assignments: rows,
                disabled: disabled,
              ));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}

Future<String?> showPasswordReset(BuildContext context, String username) {
  final password = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text('Reset password for $username'),
      content: TextField(
        controller: password,
        obscureText: true,
        autofocus: true,
        decoration: InputDecoration(
          labelText:
              'New password (min ${LocalAuthProvider.minPasswordLength} characters)',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, password.text),
          child: const Text('Reset'),
        ),
      ],
    ),
  );
}
