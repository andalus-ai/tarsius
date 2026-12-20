import 'dart:async';
import 'dart:convert';

import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where the audit trail is kept (override with a persistent store).
final auditStoreProvider = Provider<KeyValueStore>(
  (ref) => InMemoryKeyValueStore(),
);

/// Id of the signed-in principal; set by the auth state (kept here to avoid a
/// dependency cycle between audit and auth state).
final auditActorProvider = StateProvider<String>((ref) => 'anonymous');

class AuditNotifier extends Notifier<List<AuditEvent>> {
  static const storeKey = 'tarsius.audit';
  static const maxEvents = 500;
  bool _disposed = false;

  @override
  List<AuditEvent> build() {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    Future.microtask(_load);
    return const [];
  }

  Future<void> _load() async {
    final raw = await ref.read(auditStoreProvider).read(storeKey);
    if (raw == null || _disposed) return;
    try {
      final saved = [
        for (final e in (jsonDecode(raw) as List))
          AuditEvent.fromJson(Map<String, dynamic>.from(e as Map)),
      ];
      state = [...state, ...saved].take(maxEvents).toList();
    } catch (_) {
      // A damaged audit file must not block the app; new events start a fresh trail.
    }
  }

  /// Newest first. [actor] defaults to the signed-in principal.
  void record(String action, {String? target, String? detail, String? actor}) {
    if (_disposed) return;
    final event = AuditEvent(
      at: DateTime.now(),
      actor: actor ?? ref.read(auditActorProvider),
      action: action,
      target: target,
      detail: detail,
    );
    state = [event, ...state].take(maxEvents).toList();
    unawaited(
      ref
          .read(auditStoreProvider)
          .write(storeKey, jsonEncode(state.map((e) => e.toJson()).toList())),
    );
  }
}

final auditProvider = NotifierProvider<AuditNotifier, List<AuditEvent>>(
  AuditNotifier.new,
);
