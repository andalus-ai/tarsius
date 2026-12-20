import 'package:flutter/material.dart';

const _series = [
  Color(0xFF2563EB),
  Color(0xFFF59E0B),
  Color(0xFF10B981),
  Color(0xFFEF4444),
  Color(0xFF8B5CF6),
  Color(0xFF06B6D4),
  Color(0xFFEC4899),
  Color(0xFF84CC16),
];

Color seriesColor(int index) => _series[index % _series.length];
