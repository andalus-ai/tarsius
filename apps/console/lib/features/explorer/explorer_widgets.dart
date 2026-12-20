import 'package:flutter/material.dart';

const explorerWindows = <(String, Duration)>[
  ('15 min', Duration(minutes: 15)),
  ('1 hour', Duration(hours: 1)),
  ('6 hours', Duration(hours: 6)),
  ('24 hours', Duration(hours: 24)),
];

class WindowDropdown extends StatelessWidget {
  const WindowDropdown({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final Duration value;
  final ValueChanged<Duration> onChanged;

  @override
  Widget build(BuildContext context) {
    // A panel can hand over a window that isn't one of the presets (e.g. 30 min);
    // show it instead of tripping the dropdown's "value must be an item" assert.
    final known = explorerWindows.any((w) => w.$2 == value);
    return DropdownButton<Duration>(
      value: value,
      items: [
        for (final w in explorerWindows)
          DropdownMenuItem(value: w.$2, child: Text(w.$1)),
        if (!known)
          DropdownMenuItem(value: value, child: Text('${value.inMinutes} min')),
      ],
      onChanged: (v) => v == null ? null : onChanged(v),
    );
  }
}

/// Query input row shared by every explorer: [field] + window + Run.
class ExplorerBar extends StatelessWidget {
  const ExplorerBar({
    super.key,
    required this.controller,
    required this.hint,
    required this.window,
    required this.onWindow,
    required this.onRun,
    this.extra,
  });

  final TextEditingController controller;
  final String hint;
  final Duration window;
  final ValueChanged<Duration> onWindow;
  final VoidCallback onRun;
  final Widget? extra;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 280, maxWidth: 760),
          child: TextField(
            controller: controller,
            onSubmitted: (_) => onRun(),
            style: const TextStyle(fontFamily: 'monospace'),
            decoration: InputDecoration(
              labelText: hint,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ),
        WindowDropdown(value: window, onChanged: onWindow),
        if (extra != null) extra!,
        FilledButton.icon(
          onPressed: onRun,
          icon: const Icon(Icons.play_arrow),
          label: const Text('Run'),
        ),
      ],
    ),
  );
}
