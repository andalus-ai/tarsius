import 'package:tarsius_auth/tarsius_auth.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'shell/console_shell.dart';

class ConsoleApp extends ConsumerWidget {
  const ConsoleApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    title: 'Tarsius',
    debugShowCheckedModeBanner: false,
    theme: tarsiusTheme(Brightness.light),
    darkTheme: tarsiusTheme(Brightness.dark),
    themeMode: ref.watch(themeModeProvider),
    home: const AuthGate(child: ConsoleShell()),
  );
}
