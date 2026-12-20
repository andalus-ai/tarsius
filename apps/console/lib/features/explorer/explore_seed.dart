import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Hands a pending "Explore" request of [kind] to an explorer page, once.
/// Call from a post-frame callback (providers can't change during build).
void consumeExploreSeed(
  WidgetRef ref,
  SignalKind kind,
  void Function(QuerySpec spec) apply,
) {
  final request = ref.read(exploreRequestProvider);
  if (request == null || request.spec.kind != kind) return;
  ref.read(exploreRequestProvider.notifier).consume();
  apply(request.spec);
}
