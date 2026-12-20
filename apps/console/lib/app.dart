import 'package:tarsius_auth/tarsius_auth.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';

import 'shell/console_shell.dart';

class ConsoleApp extends StatelessWidget {
  const ConsoleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Andalus Observability',
    debugShowCheckedModeBanner: false,
    theme: tarsiusTheme(Brightness.light),
    darkTheme: tarsiusTheme(Brightness.dark),
    home: const AuthGate(child: ConsoleShell()),
  );
}
