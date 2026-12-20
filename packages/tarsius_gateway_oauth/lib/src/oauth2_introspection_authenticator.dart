import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_gateway/tarsius_gateway.dart';

/// Resolves a verified external identity to Tarsius-owned authorization data.
///
/// Implementations must use a stable issuer + subject key and load role
/// assignments from a trusted directory. Never derive Tarsius roles or scope
/// grants from untrusted request data or arbitrary token claims.
abstract interface class OidcPrincipalDirectory {
  Future<Principal?> resolve({
    required String issuer,
    required String subject,
  });
}

/// Validates OAuth 2.0 access tokens using the provider's RFC 7662
/// introspection endpoint, then maps the verified subject to a Tarsius
/// [Principal]. This supports opaque tokens and JWT access tokens without
/// implementing JWT/JWKS cryptography in this package.
///
/// The authorization server is responsible for validating token signature,
/// issuer, expiry, revocation and client/resource binding before returning
/// introspection metadata. Tarsius independently checks the returned issuer,
/// audience and time claims before resolving server-owned role assignments.
class OAuth2IntrospectionAuthenticator implements GatewayAuthenticator {
  OAuth2IntrospectionAuthenticator({
    required this.introspectionEndpoint,
    required this.clientId,
    required this.clientSecret,
    required this.expectedIssuer,
    required this.expectedAudience,
    required OidcPrincipalDirectory principals,
    http.Client? client,
    this.timeout = const Duration(seconds: 5),
    this.maxResponseBytes = 16 * 1024,
    DateTime Function()? clock,
  })  : _principals = principals,
        _ownsClient = client == null,
        _client = client ?? http.Client(),
        _clock = clock ?? DateTime.now {
    if (introspectionEndpoint.scheme != 'https' &&
        introspectionEndpoint.host != 'localhost' &&
        introspectionEndpoint.host != '127.0.0.1') {
      throw ArgumentError('Introspection endpoint must use HTTPS.');
    }
    if (introspectionEndpoint.host.isEmpty ||
        introspectionEndpoint.userInfo.isNotEmpty ||
        introspectionEndpoint.query.isNotEmpty ||
        introspectionEndpoint.fragment.isNotEmpty) {
      throw ArgumentError('Invalid introspection endpoint URI.');
    }
    if (clientId.isEmpty ||
        clientSecret.isEmpty ||
        expectedIssuer.isEmpty ||
        expectedAudience.isEmpty) {
      throw ArgumentError('OAuth client and expected issuer/audience are required.');
    }
    if (timeout <= Duration.zero || maxResponseBytes < 256) {
      throw ArgumentError('Invalid introspection timeout or response limit.');
    }
  }

  final Uri introspectionEndpoint;
  final String clientId;
  final String clientSecret;
  final String expectedIssuer;
  final String expectedAudience;
  final OidcPrincipalDirectory _principals;
  final bool _ownsClient;
  final http.Client _client;
  final Duration timeout;
  final int maxResponseBytes;
  final DateTime Function() _clock;

  /// Releases the internally-created HTTP client. An injected client remains
  /// owned by the caller and is not closed here.
  void close() {
    if (_ownsClient) _client.close();
  }

  @override
  Future<Principal?> authenticate(String bearerToken) async {
    if (bearerToken.isEmpty ||
        bearerToken.trim() != bearerToken ||
        bearerToken.length > 16 * 1024 ||
        bearerToken.contains(RegExp(r'\s'))) {
      return null;
    }

    // RFC 6749 §2.3.1 form-encodes each credential before HTTP Basic encoding.
    final basicCredentials =
        '${Uri.encodeComponent(clientId)}:${Uri.encodeComponent(clientSecret)}';
    final request = http.Request('POST', introspectionEndpoint)
      ..headers.addAll({
        'authorization': 'Basic ${base64Encode(utf8.encode(basicCredentials))}',
        'content-type': 'application/x-www-form-urlencoded',
        'accept': 'application/json',
        'cache-control': 'no-store',
      })
      ..bodyFields = {'token': bearerToken, 'token_type_hint': 'access_token'};

    final http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(timeout);
    } on TimeoutException {
      throw const GatewayException('identity_provider_timeout', 503);
    } on Exception {
      throw const GatewayException('identity_provider_unavailable', 503);
    }

    if (response.statusCode != 200) {
      await response.stream.drain<void>();
      throw const GatewayException('identity_provider_unavailable', 503);
    }

    final contentType =
        response.headers['content-type']?.split(';').first.trim().toLowerCase();
    if (contentType != 'application/json') {
      await response.stream.drain<void>();
      throw const GatewayException('identity_response_invalid', 502);
    }
    if (response.contentLength != null &&
        response.contentLength! > maxResponseBytes) {
      await response.stream.drain<void>();
      throw const GatewayException('identity_response_too_large', 502);
    }

    final bytes = <int>[];
    try {
      await for (final chunk in response.stream.timeout(timeout)) {
        if (bytes.length + chunk.length > maxResponseBytes) {
          throw const GatewayException('identity_response_too_large', 502);
        }
        bytes.addAll(chunk);
      }
    } on GatewayException {
      rethrow;
    } on TimeoutException {
      throw const GatewayException('identity_provider_timeout', 503);
    } on Exception {
      throw const GatewayException('identity_provider_unavailable', 503);
    }

    final Map<String, dynamic> claims;
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map) throw const FormatException('Expected JSON object.');
      claims = Map<String, dynamic>.from(decoded);
    } on FormatException {
      throw const GatewayException('identity_response_invalid', 502);
    }

    if (claims['active'] != true || claims['iss'] != expectedIssuer) {
      return null;
    }

    final audience = claims['aud'];
    final audienceMatches = audience is String
        ? audience == expectedAudience
        : audience is List && audience.whereType<String>().contains(expectedAudience);
    if (!audienceMatches) return null;

    final subject = claims['sub'];
    final expiry = _numericDate(claims['exp']);
    final notBefore = claims.containsKey('nbf')
        ? _numericDate(claims['nbf'])
        : null;
    final now = _clock().toUtc();
    if (subject is! String ||
        subject.isEmpty ||
        subject.length > 512 ||
        expiry == null ||
        !expiry.isAfter(now) ||
        (claims.containsKey('nbf') && notBefore == null) ||
        (notBefore != null && notBefore.isAfter(now))) {
      return null;
    }

    try {
      return await _principals.resolve(
        issuer: expectedIssuer,
        subject: subject,
      );
    } on Exception {
      throw const GatewayException('identity_directory_unavailable', 503);
    }
  }

  DateTime? _numericDate(Object? value) {
    if (value is! num || !value.isFinite) return null;
    final seconds = value.toDouble();
    if (seconds < 0 || seconds > 253402300799) return null;
    return DateTime.fromMillisecondsSinceEpoch(
      (seconds * 1000).round(),
      isUtc: true,
    );
  }
}
