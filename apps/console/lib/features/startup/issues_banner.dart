import 'package:tarsius_persistence/tarsius_persistence.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shows persistence problems (corrupt or unsavable data) until dismissed.
class IssuesBanner extends ConsumerStatefulWidget {
  const IssuesBanner({super.key});

  @override
  ConsumerState<IssuesBanner> createState() => _IssuesBannerState();
}

class _IssuesBannerState extends ConsumerState<IssuesBanner> {
  bool _dismissed = false;

  @override
  Widget build(BuildContext context) {
    final issues =
        ref.watch(tarsiusPersistenceProvider)?.issues ?? const <String>[];
    if (_dismissed || issues.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return MaterialBanner(
      backgroundColor: scheme.errorContainer,
      content: Text(
        issues.join('\n'),
        style: TextStyle(color: scheme.onErrorContainer),
      ),
      leading: Icon(Icons.warning_amber, color: scheme.onErrorContainer),
      actions: [
        TextButton(
          onPressed: () => setState(() => _dismissed = true),
          child: const Text('Dismiss'),
        ),
      ],
    );
  }
}
