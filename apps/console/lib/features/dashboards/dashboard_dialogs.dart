import 'dart:convert';

import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showExportDialog(BuildContext context, DashboardDefinition d) {
  final text = const JsonEncoder.withIndent('  ').convert(d.toJson());
  return showDialog<void>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text('Export "${d.name}"'),
      content: SizedBox(
        width: 640,
        child: SingleChildScrollView(
          child: SelectableText(
            text,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Clipboard.setData(ClipboardData(text: text)),
          child: const Text('Copy'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

Future<void> showImportDialog(BuildContext context, WidgetRef ref) {
  final controller = TextEditingController();
  String? error;
  return showDialog<void>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Import dashboard JSON'),
        content: SizedBox(
          width: 640,
          child: TextField(
            controller: controller,
            maxLines: 16,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              errorText: error,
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
              try {
                final def = DashboardDefinition.fromJson(
                  jsonDecode(controller.text) as Map<String, dynamic>,
                );
                ref.read(userDashboardsProvider.notifier).upsert(def);
                ref.read(selectedDashboardIdProvider.notifier).select(def.id);
                Navigator.pop(context);
              } catch (e) {
                setState(() => error = 'Invalid dashboard: $e');
              }
            },
            child: const Text('Import'),
          ),
        ],
      ),
    ),
  );
}
