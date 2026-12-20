import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showAddProviderDialog(BuildContext context, WidgetRef ref) {
  final name = TextEditingController();
  final url = TextEditingController(text: 'http://localhost:9090');
  final token = TextEditingController();
  var type = ProviderType.prometheus;
  String? error;

  const defaults = {
    ProviderType.prometheus: 'http://localhost:9090',
    ProviderType.loki: 'http://localhost:3100',
    ProviderType.tempo: 'http://localhost:3200',
  };

  return showDialog<void>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Add provider'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<ProviderType>(
                value: type,
                decoration: const InputDecoration(labelText: 'Type'),
                items: [
                  for (final t in defaults.keys)
                    DropdownMenuItem(value: t, child: Text(t.label)),
                ],
                onChanged: (t) => setState(() {
                  type = t ?? type;
                  url.text = defaults[type]!;
                }),
              ),
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              TextField(
                controller: url,
                decoration: const InputDecoration(labelText: 'Base URL'),
              ),
              TextField(
                controller: token,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Bearer token (optional)',
                ),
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
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final uri = Uri.tryParse(url.text.trim());
              if (name.text.trim().isEmpty ||
                  uri == null ||
                  !uri.hasScheme ||
                  uri.host.isEmpty) {
                setState(() => error = 'Enter a name and a valid http(s) URL.');
                return;
              }
              ref
                  .read(providerConfigsProvider.notifier)
                  .upsert(
                    ProviderConfig(
                      id: '${type.name}-${DateTime.now().millisecondsSinceEpoch}',
                      name: name.text.trim(),
                      type: type,
                      baseUrl: url.text.trim(),
                      bearerToken: token.text.trim().isEmpty
                          ? null
                          : token.text.trim(),
                    ),
                  );
              Navigator.pop(context);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    ),
  );
}
