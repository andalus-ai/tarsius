import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/auth_state.dart';

/// Avatar with the user's name and roles, and Sign out.
class UserMenu extends ConsumerWidget {
  const UserMenu({super.key, this.extraItems = const [], this.onExtra});

  /// Extra menu entries; their values are reported to [onExtra].
  final List<PopupMenuEntry<String>> extraItems;
  final ValueChanged<String>? onExtra;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(principalProvider);
    if (p == null) return const SizedBox.shrink();
    final initials = p.displayName.trim().isEmpty
        ? '?'
        : p.displayName.trim()[0].toUpperCase();
    return PopupMenuButton<String>(
      tooltip: p.displayName,
      onSelected: (v) {
        if (v == 'signout') {
          ref.read(authStateProvider.notifier).signOut();
        } else {
          onExtra?.call(v);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                p.displayName,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              for (final RoleAssignment a in p.assignments)
                Text(
                  a.describe(),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        ...extraItems,
        const PopupMenuItem(value: 'signout', child: Text('Sign out')),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: CircleAvatar(radius: 14, child: Text(initials)),
      ),
    );
  }
}
