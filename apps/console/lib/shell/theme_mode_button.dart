import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Cycles system → light → dark.
class ThemeModeButton extends ConsumerWidget {
  const ThemeModeButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final (icon, label, next) = switch (mode) {
      ThemeMode.system => (Icons.brightness_auto, 'system', ThemeMode.light),
      ThemeMode.light => (Icons.light_mode_outlined, 'light', ThemeMode.dark),
      ThemeMode.dark => (Icons.dark_mode_outlined, 'dark', ThemeMode.system),
    };
    return IconButton(
      tooltip: 'Theme: $label (tap to change)',
      icon: Icon(icon),
      onPressed: () => ref.read(themeModeProvider.notifier).set(next),
    );
  }
}
