import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_editor/tarsius_editor.dart';

import '../../shell/console_section.dart';

/// Only people who may edit dashboards are offered "Add to dashboard".
bool canAddToDashboard(WidgetRef ref) =>
    ref.watch(accessCheckerProvider).canAnywhere(Permission.dashboardsWrite);

/// A short panel title taken from the query.
String suggestedPanelTitle(String expression, String fallback) {
  final q = expression.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (q.isEmpty) return fallback;
  return q.length > 48 ? '${q.substring(0, 47)}…' : q;
}

/// Runs the add-to-dashboard flow and offers a shortcut to the result.
Future<void> addExplorerQueryToDashboard(
  BuildContext context,
  WidgetRef ref, {
  required PanelType type,
  required QuerySpec spec,
  required String title,
}) async {
  // The snackbar action can outlive this page, so capture the container now.
  final container = ProviderScope.containerOf(context);
  final added = await addQueryToDashboardFlow(
    context,
    ref,
    type: type,
    spec: spec,
    suggestedTitle: title,
  );
  if (added == null || !context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text('Added to "${added.dashboardName}"'),
        action: SnackBarAction(
          label: 'View',
          onPressed: () => container
              .read(sectionProvider.notifier)
              .select(ConsoleSection.dashboards),
        ),
      ),
    );
}
