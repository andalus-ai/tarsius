import 'package:tarsius_auth/tarsius_auth.dart';
import 'package:flutter/widgets.dart';

/// Console wrapper so the shell depends on one admin entry point.
class AdminSection extends StatelessWidget {
  const AdminSection({super.key});

  @override
  Widget build(BuildContext context) => const AdminPage();
}
