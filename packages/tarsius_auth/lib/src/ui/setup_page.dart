import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/local_auth_provider.dart';
import '../state/auth_state.dart';
import 'credentials_form.dart';

/// First run: there is deliberately no default account or password.
class SetupPage extends ConsumerStatefulWidget {
  const SetupPage({super.key});

  @override
  ConsumerState<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends ConsumerState<SetupPage> {
  final _username = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_username, _name, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final problem = _username.text.trim().isEmpty
        ? 'Choose a username.'
        : LocalAuthProvider.passwordProblem(_password.text) ??
            (_password.text != _confirm.text ? 'The passwords do not match.' : null);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await ref
        .read(authStateProvider.notifier)
        .completeSetup(_username.text, _name.text, _password.text);
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AuthCard(
        title: 'Create the administrator',
        subtitle: 'This account can manage users, providers and all settings.',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            controller: _username,
            autofocus: true,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Username', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Display name', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          PasswordField(controller: _password, label: 'Password (min ${LocalAuthProvider.minPasswordLength} characters)'),
          const SizedBox(height: 12),
          PasswordField(controller: _confirm, label: 'Confirm password', onSubmitted: _submit),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Create account'),
          ),
        ]),
      );
}
