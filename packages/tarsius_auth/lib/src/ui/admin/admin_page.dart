import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/auth_state.dart';
import 'audit_tab.dart';
import 'users_tab.dart';

/// Users (when the backend manages them and the caller may) and the audit trail.
class AdminPage extends ConsumerWidget {
  const AdminPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(accessCheckerProvider);
    final directory = ref.watch(userDirectoryProvider);
    final tabs = <(String, Widget)>[
      if (directory != null && access.can(Permission.usersManage))
        ('Users', UsersTab(directory: directory)),
      if (access.can(Permission.auditRead)) ('Audit trail', const AuditTab()),
    ];
    if (tabs.isEmpty)
      return const EmptyView(
        message: 'Nothing to administer with your permissions.',
      );
    return DefaultTabController(
      length: tabs.length,
      child: Column(
        children: [
          TabBar(tabs: [for (final t in tabs) Tab(text: t.$1)]),
          Expanded(child: TabBarView(children: [for (final t in tabs) t.$2])),
        ],
      ),
    );
  }
}
