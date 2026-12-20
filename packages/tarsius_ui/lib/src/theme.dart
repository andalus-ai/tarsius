import 'package:flutter/material.dart';

ThemeData tarsiusTheme(Brightness brightness) => ThemeData(
  useMaterial3: true,
  brightness: brightness,
  colorSchemeSeed: const Color(0xFF0F766E),
  visualDensity: VisualDensity.compact,
  cardTheme: const CardThemeData(margin: EdgeInsets.zero),
);
