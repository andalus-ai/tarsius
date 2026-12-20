import 'package:tarsius_persistence/tarsius_persistence.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> confirmAndResetSavedData(
  BuildContext context,
  WidgetRef ref,
) async {
  final persistence = ref.read(tarsiusPersistenceProvider);
  if (persistence == null) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text('Reset saved data?'),
      content: const Text(
        'Deletes saved dashboards, alert rules, providers, incidents and tokens. User accounts are kept. Defaults return after restart.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Reset'),
        ),
      ],
    ),
  );
  if (ok == true) await persistence.clearAll();
}
