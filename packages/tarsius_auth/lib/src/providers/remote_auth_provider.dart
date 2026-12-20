import 'dart:convert';

import 'package:tarsius_core/tarsius_core.dart';
import 'package:http/http.dart' as http;

/// Authenticates against a server/BFF you operate. Contract:
///
///   POST {baseUrl}/auth/login   {username, password}
///        → 200 {token, expiresAt (ISO-8601, optional), principal: Principal JSON}
///   GET  {baseUrl}/auth/session  (Authorization: Bearer <token>) → 200 {principal} | 401
///   POST {baseUrl}/auth/logout   (Authorization: Bearer <token>)
///
/// Because the server issues and validates the token, this is the mode that
/// gives real enforcement. The token is kept in [secrets] only.
class RemoteAuthProvider extends AuthProvider {
  RemoteAuthProvider({
    required this.baseUrl,
    required KeyValueStore secrets,
    http.Client? client,
  }) : _secrets = secrets,
       _client = client ?? http.Client();

  static const tokenKey = 'tarsius.auth.remote-session';

  final Uri baseUrl;
  final KeyValueStore _secrets;
  final http.Client _client;

  @override
  String get name => 'Server sign-in';

  Uri _uri(String path) => baseUrl.replace(
    path: '${baseUrl.path.replaceAll(RegExp(r'/+$'), '')}$path',
  );

  Session _parse(Map<String, dynamic> j, String token, DateTime? expires) =>
      Session(
        token: token,
        principal: Principal.fromJson(
          Map<String, dynamic>.from(j['principal'] as Map),
        ),
        expiresAt: expires,
      );

  @override
  Future<Session> signIn({
    required String username,
    required String password,
  }) async {
    final http.Response res;
    try {
      res = await _client
          .post(
            _uri('/auth/login'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'username': username, 'password': password}),
          )
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      throw AuthException('Could not reach the sign-in server.');
    }
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw AuthException('Invalid username or password.');
    }
    if (res.statusCode != 200)
      throw AuthException('Sign-in failed (HTTP ${res.statusCode}).');
    final j = jsonDecode(res.body) as Map<String, dynamic>;
    final expires = j['expiresAt'] == null
        ? null
        : DateTime.parse(j['expiresAt'] as String);
    final token = j['token'] as String;
    await _secrets.write(
      tokenKey,
      jsonEncode({'token': token, 'expiresAt': j['expiresAt']}),
    );
    return _parse(j, token, expires);
  }

  @override
  Future<Session?> restore() async {
    final raw = await _secrets.read(tokenKey);
    if (raw == null) return null;
    try {
      final saved = jsonDecode(raw) as Map<String, dynamic>;
      final token = saved['token'] as String;
      final expires = saved['expiresAt'] == null
          ? null
          : DateTime.parse(saved['expiresAt'] as String);
      if (expires != null && !expires.isAfter(DateTime.now()))
        throw const FormatException('expired');
      final res = await _client
          .get(
            _uri('/auth/session'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw const FormatException('rejected');
      return _parse(
        jsonDecode(res.body) as Map<String, dynamic>,
        token,
        expires,
      );
    } catch (_) {
      await _secrets.delete(tokenKey);
      return null;
    }
  }

  @override
  Future<void> signOut() async {
    final raw = await _secrets.read(tokenKey);
    await _secrets.delete(tokenKey);
    if (raw == null) return;
    try {
      final token =
          (jsonDecode(raw) as Map<String, dynamic>)['token'] as String;
      await _client
          .post(
            _uri('/auth/logout'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // Best effort: the local token is already gone.
    }
  }
}
