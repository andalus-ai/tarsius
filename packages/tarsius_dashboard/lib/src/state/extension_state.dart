import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Extensions registered by the host (console or embedding application).
final extensionsProvider = Provider<List<MonitoringExtension>>(
  (ref) => const [],
);
