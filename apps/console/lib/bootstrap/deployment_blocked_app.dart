import 'package:flutter/material.dart';

/// Shown instead of booting with adapters that do not satisfy the selected
/// deployment profile. This is intentionally a blocking screen.
class DeploymentBlockedApp extends StatelessWidget {
  const DeploymentBlockedApp({
    required this.profileName,
    required this.issues,
    super.key,
  });

  final String profileName;
  final List<String> issues;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Tarsius deployment configuration',
    debugShowCheckedModeBanner: false,
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lock_outline, size: 40),
                  const SizedBox(height: 20),
                  Text(
                    'Cannot start $profileName profile',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'The configured runtime does not meet this profile’s '
                    'requirements. Startup has been blocked to avoid an '
                    'insecure or misleading deployment.',
                  ),
                  const SizedBox(height: 20),
                  for (final issue in issues)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('•  '),
                          Expanded(child: Text(issue)),
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),
                  const SelectableText(
                    'Configure the required adapters and restart Tarsius. '
                    'Do not disable these checks in production.',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
