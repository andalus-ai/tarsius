import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

/// PBKDF2-HMAC-SHA256 (32-byte output) with per-user random salts.
class PasswordHasher {
  const PasswordHasher({this.iterations = 100000});
  final int iterations;

  static Uint8List randomBytes(int n) {
    final r = Random.secure();
    return Uint8List.fromList(List.generate(n, (_) => r.nextInt(256)));
  }

  /// Runs off the UI isolate where the platform supports it.
  Future<Uint8List> derive(String password, List<int> salt, {int? iterations}) =>
      compute(_pbkdf2, [password, Uint8List.fromList(salt), iterations ?? this.iterations]);

  static bool constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}

/// Exposed for tests (RFC 6070-style vectors).
Uint8List pbkdf2Sha256(String password, List<int> salt, int iterations) =>
    _pbkdf2([password, Uint8List.fromList(salt), iterations]);

Uint8List _pbkdf2(List<Object> args) {
  final password = args[0] as String;
  final salt = args[1] as Uint8List;
  final iterations = args[2] as int;
  final hmac = Hmac(sha256, utf8.encode(password));
  var u = Uint8List.fromList(hmac.convert([...salt, 0, 0, 0, 1]).bytes);
  final t = Uint8List.fromList(u);
  for (var i = 1; i < iterations; i++) {
    u = Uint8List.fromList(hmac.convert(u).bytes);
    for (var j = 0; j < t.length; j++) {
      t[j] ^= u[j];
    }
  }
  return t;
}
