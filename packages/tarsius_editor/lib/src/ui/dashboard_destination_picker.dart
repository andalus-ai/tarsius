import 'package:flutter/material.dart';
import 'package:tarsius_core/tarsius_core.dart';

/// Where a new panel goes: an existing dashboard, or a new one with a name.
typedef DashboardDestination = ({String? existingId, String? newName});

/// Returns null when cancelled. Dashboards are listed in the order given; with
/// none to pick from, "New dashboard" is preselected.
Future<DashboardDestination?> showDashboardDestinationPicker(
  BuildContext context,
  List<DashboardDefinition> dashboards,
) {
  // Empty string stands for "new dashboard".
  var selected = dashboards.isEmpty ? '' : dashboards.first.id;
  final name = TextEditingController();
  String? error;

  return showDialog<DashboardDestination>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (context, setState) {
        Widget option(String id, String title, {String? subtitle}) => ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            selected == id
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
            color: selected == id
                ? Theme.of(context).colorScheme.primary
                : null,
          ),
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle),
          onTap: () => setState(() {
            selected = id;
            error = null;
          }),
        );

        return AlertDialog(
          title: const Text('Add to dashboard'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final d in dashboards)
                    option(d.id, d.name, subtitle: '${d.panels.length} panels'),
                  option('', 'New dashboard'),
                  if (selected.isEmpty)
                    TextField(
                      controller: name,
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: 'Dashboard name',
                        errorText: error,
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
                if (selected.isEmpty && name.text.trim().isEmpty) {
                  setState(() => error = 'Name is required');
                  return;
                }
                Navigator.pop(context, (
                  existingId: selected.isEmpty ? null : selected,
                  newName: selected.isEmpty ? name.text.trim() : null,
                ));
              },
              child: const Text('Continue'),
            ),
          ],
        );
      },
    ),
  );
}
