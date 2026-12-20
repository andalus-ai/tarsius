import 'dart:convert';

import 'package:tarsius_core/tarsius_core.dart';

/// One versioned JSON document in a [KeyValueStore].
///
/// Unreadable data (corruption, unknown version) never crashes startup: it is
/// copied to `<key>.corrupt`, reported through [issues] and treated as absent.
class JsonRepository<T> {
  JsonRepository({
    required this.key,
    required this.encode,
    required this.decode,
    this.version = 1,
  });

  final String key;
  final int version;
  final Object? Function(T value) encode;
  final T Function(Object? json) decode;
  String? _lastSaved;

  Future<T?> load(KeyValueStore store, List<String> issues) async {
    final raw = await store.read(key);
    if (raw == null) return null;
    try {
      final envelope = jsonDecode(raw) as Map<String, dynamic>;
      if (envelope['v'] != version) {
        throw FormatException('unsupported version ${envelope['v']}');
      }
      _lastSaved = raw;
      return decode(envelope['data']);
    } catch (e) {
      issues.add(
        'Saved "$key" could not be restored ($e). A copy was kept as "$key.corrupt".',
      );
      await store.write('$key.corrupt', raw);
      return null;
    }
  }

  /// Skips the write when nothing changed since the last load/save.
  Future<void> save(KeyValueStore store, T value) async {
    final raw = jsonEncode({'v': version, 'data': encode(value)});
    if (raw == _lastSaved) return;
    await store.write(key, raw);
    _lastSaved = raw;
  }

  Future<void> clear(KeyValueStore store) async {
    _lastSaved = null;
    await store.delete(key);
    await store.delete('$key.corrupt');
  }
}

List<T> decodeList<T>(Object? json, T Function(Map<String, dynamic> j) item) =>
    [for (final e in (json as List)) item(Map<String, dynamic>.from(e as Map))];
