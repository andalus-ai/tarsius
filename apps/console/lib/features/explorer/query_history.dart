import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tarsius_core/tarsius_core.dart';

/// Most recent queries per explorer (this session), newest first, no duplicates.
class QueryHistoryNotifier extends FamilyNotifier<List<String>, SignalKind> {
  static const maxEntries = 10;

  @override
  List<String> build(SignalKind arg) => const [];

  void add(String query) {
    final q = query.trim();
    if (q.isEmpty) return;
    state = [q, ...state.where((e) => e != q)].take(maxEntries).toList();
  }

  void clear() => state = const [];
}

final queryHistoryProvider =
    NotifierProvider.family<QueryHistoryNotifier, List<String>, SignalKind>(
      QueryHistoryNotifier.new,
    );
