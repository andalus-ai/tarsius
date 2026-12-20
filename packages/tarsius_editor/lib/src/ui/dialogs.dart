import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter/material.dart';

import 'panel_type_info.dart';

Future<PanelType?> showPanelTypePicker(BuildContext context) =>
    showDialog<PanelType>(
      context: context,
      builder: (_) => SimpleDialog(
        title: const Text('Add panel'),
        children: [
          for (final t in PanelType.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, t),
              child: Row(
                children: [
                  Icon(t.icon),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.label,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          t.description,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );

typedef DashboardProps = ({String name, String description});

Future<DashboardProps?> showDashboardPropertiesDialog(
  BuildContext context, {
  DashboardDefinition? existing,
}) {
  final name = TextEditingController(text: existing?.name ?? '');
  final description = TextEditingController(text: existing?.description ?? '');
  String? error;
  return showDialog<DashboardProps>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(
          existing == null ? 'New dashboard' : 'Dashboard properties',
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Name',
                  errorText: error,
                ),
              ),
              TextField(
                controller: description,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (name.text.trim().isEmpty) {
                setState(() => error = 'Name is required');
                return;
              }
              Navigator.pop(context, (
                name: name.text.trim(),
                description: description.text.trim(),
              ));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  String action = 'Delete',
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}
