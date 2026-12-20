import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:jose/jose.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_gateway/tarsius_gateway.dart';

/// Validates signed JWT access tokens using OIDC discovery and the provider's
/// rotating JWKS. This package deliberately does not implement browser login,
/// authorization-code/PKCE, refresh-token storage, or ID-token client flows.
class OidcJwksAuthenticator implements GatewayAuthenticator {
  OidcJwksAuthenticator({
    required this.issuer,
    required this.expectedAudience,
    required GatewayPrincipalDirectory principals,
    http.Client? client,
    this.timeout = const Duration(seconds: 5),
    this.maxResponseBytes = 64 * 1024,
    this.jwksCacheDuration = const Duration(minutes: 15),
    this.clockSkew = const Duration(seconds: 60),
    Set<String> allowedAlgorithms = const {
      'RS256',
      'RS384',
      'RS512',
      'ES256',
      'ES384',
      'ES512',
    },
    DateTime Function()? clock,
  })  : _principals = principals,
        allowedAlgorithms = Set.unmodifiable(allowedAlgorithms),
        _ownsClient = client == null,
        _client = client ?? http.Client(),
        _clock = clock ?? DateTime.now {
    if (issuer.scheme != 'https' ||
        issuer.host.isEmpty ||
        issuer.userInfo.isNotEmpty ||
        issuer.query.isNotEmpty ||
        issuer.fragment.isNotEmpty) {
      throw ArgumentError('OIDC issuer must be a clean HTTPS URI.');
    }
    if (expectedAudience.trim().isEmpty) {
      throw ArgumentError('Expected API audience is required.');
    }
    if (timeout <= Duration.zero ||
        maxResponseBytes < 1024 ||
        jwksCacheDuration <= Duration.zero ||
        clockSkew < Duration.zero) {
      throw ArgumentError('Invalid OIDC timeout, response, cache, or clock settings.');
    }
    if (allowedAlgorithms.isEmpty ||
        !allowedAlgorithms.every(_supportedAlgorithms.contains)) {
      throw ArgumentError('Only explicitly supported asymmetric algorithms may be enabled.');
    }
  }

  static const Set<String> _supportedAlgorithms = {
    'RS256',
    'RS384',
    'RS512',
    'ES256',
    'ES384',
    'ES512',
  };

  final Uri issuer;
  final String expectedAudience;
  final GatewayPrincipalDirectory _principals;
  final bool _ownsClient;
  final http.Client _client;
  final Duration timeout;
  final int maxResponseBytes;
  final Duration jwksCacheDuration;
  final Duration clockSkew;
  final Set<String> allowedAlgorithms;
  final DateTime Function() _clock;

  _OidcMetadata? _cachedMetadata;
  DateTime? _metadataExpiresAt;
  Future<_OidcMetadata>? _loadingMetadata;

  /// Releases the internally-created HTTP client. Injected clients remain
  /// owned by the caller.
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

    final Map<String, dynamic> header;
    final JsonWebToken jwt;
    try {
      final parts = bearerToken.split('.');
      if (parts.length != 3 || parts.any((part) => part.isEmpty)) return null;
      final decodedHeader = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts.first))),
      );
      if (decodedHeader is! Map) return null;
      header = Map<String, dynamic>.from(decodedHeader);
      jwt = JsonWebToken.unverified(bearerToken);
    } on FormatException {
      return null;
    } on JoseException {
      return null;
    }

    final algorithm = header['alg'];
    final keyId = header['kid'];
    final tokenType = header['typ'];
    if (algorithm is! String ||
        !allowedAlgorithms.contains(algorithm) ||
        keyId is! String ||
        keyId.isEmpty ||
        keyId.length > 256 ||
        (tokenType != null &&
            tokenType is String &&
            !{'jwt', 'at+jwt'}.contains(tokenType.toLowerCase())) ||
        (tokenType != null && tokenType is! String) ||
        header.containsKey('crit') ||
        header.containsKey('b64') ||
        header.containsKey('jku') ||
        header.containsKey('jwk') ||
        header.containsKey('x5u') ||
        header.containsKey('x5c') ||
        header.containsKey('x5t') ||
        header.containsKey('x5t#S256') ||
        header.containsKey('cty')) {
      return null;
    }

    var metadata = await _loadMetadata();
    var keys = _verificationKeys(metadata.keys, keyId, algorithm);
    if (keys.isEmpty) {
      // Unknown kid is the normal signal that the provider rotated signing keys.
      metadata = await _loadMetadata(forceRefresh: true);
      keys = _verificationKeys(metadata.keys, keyId, algorithm);
    }
    if (keys.isEmpty) return null;

    final keyStore = JsonWebKeyStore()
      ..addKeySet(JsonWebKeySet.fromKeys(keys));

    final bool verified;
    try {
      verified = await jwt.verify(
        keyStore,
        allowedArguments: allowedAlgorithms.toList(growable: false),
      );
    } on Exception {
      return null;
    }
    if (!verified) return null;

    final claims = jwt.claims.toJson();
    final now = _clock().toUtc();
    final expiry = _numericDate(claims['exp']);
    final notBefore = claims.containsKey('nbf')
        ? _numericDate(claims['nbf'])
        : null;
    final issuedAt = claims.containsKey('iat')
        ? _numericDate(claims['iat'])
        : null;
    final subject = claims['sub'];

    if (claims['iss'] != issuer.toString() ||
        !_audienceMatches(claims['aud']) ||
        subject is! String ||
        subject.isEmpty ||
        subject.length > 512 ||
        expiry == null ||
        !expiry.isAfter(now.subtract(clockSkew)) ||
        (claims.containsKey('nbf') &&
            (notBefore == null ||
                notBefore.isAfter(now.add(clockSkew)))) ||
        (claims.containsKey('iat') &&
            (issuedAt == null ||
                issuedAt.isAfter(now.add(clockSkew)))) ||
        claims['nonce'] != null) {
      return null;
    }

    try {
      return await _principals.resolve(
        issuer: issuer.toString(),
        subject: subject,
      );
    } on Exception {
      throw const GatewayException('identity_directory_unavailable', 503);
    }
  }

  bool _audienceMatches(Object? audience) {
    if (audience is String) return audience == expectedAudience;
    return audience is List &&
        audience.whereType<String>().contains(expectedAudience);
  }

  List<JsonWebKey> _verificationKeys(
    JsonWebKeySet keySet,
    String kid,
    String algorithm,
  ) {
    final expectedKeyType = algorithm.startsWith('RS') ? 'RSA' : 'EC';
    final expectedCurve = switch (algorithm) {
      'ES256' => 'P-256',
      'ES384' => 'P-384',
      'ES512' => 'P-521',
      _ => null,
    };
    return keySet.keys.where((key) {
      final json = key.toJson();
      final keyOps = json['key_ops'];
      final privateMembers = const [
        'd',
        'p',
        'q',
        'dp',
        'dq',
        'qi',
        'oth',
        'k',
      ];
      final modulus = json['n'];
      var modulusLargeEnough = expectedKeyType != 'RSA';
      if (expectedKeyType == 'RSA' && modulus is String) {
        try {
          modulusLargeEnough =
              base64Url.decode(base64Url.normalize(modulus)).length >= 256;
        } on FormatException {
          modulusLargeEnough = false;
        }
      }
      return json['kid'] == kid &&
          json['kty'] == expectedKeyType &&
          (expectedCurve == null || json['crv'] == expectedCurve) &&
          modulusLargeEnough &&
          (json['use'] == null || json['use'] == 'sig') &&
          (json['alg'] == null || json['alg'] == algorithm) &&
          (keyOps == null ||
              keyOps is List && keyOps.contains('verify')) &&
          !privateMembers.any(json.containsKey);
    }).toList(growable: false);
  }

  Future<_OidcMetadata> _loadMetadata({bool forceRefresh = false}) {
    final cached = _cachedMetadata;
    final expiresAt = _metadataExpiresAt;
    if (!forceRefresh &&
        cached != null &&
        expiresAt != null &&
        _clock().isBefore(expiresAt)) {
      return Future.value(cached);
    }
    final pending = _loadingMetadata;
    if (pending != null) return pending;
    final load = _fetchMetadata();
    _loadingMetadata = load;
    return load.whenComplete(() {
      _loadingMetadata = null;
    });
  }

  Future<_OidcMetadata> _fetchMetadata() async {
    final issuerPath = issuer.path.replaceFirst(RegExp(r'/+$'), '');
    final discoveryUri = issuer.replace(
      path: '$issuerPath/.well-known/openid-configuration',
      query: '',
      fragment: '',
    );
    final discovery = await _getJson(discoveryUri);
    if (discovery['issuer'] != issuer.toString()) {
      throw const GatewayException('identity_metadata_invalid', 502);
    }

    final jwksValue = discovery['jwks_uri'];
    if (jwksValue is! String) {
      throw const GatewayException('identity_metadata_invalid', 502);
    }
    final jwksUri = Uri.tryParse(jwksValue);
    if (jwksUri == null ||
        jwksUri.scheme != 'https' ||
        jwksUri.host.isEmpty ||
        jwksUri.userInfo.isNotEmpty ||
        jwksUri.fragment.isNotEmpty) {
      throw const GatewayException('identity_metadata_invalid', 502);
    }

    final jwksJson = await _getJson(jwksUri);
    final JsonWebKeySet keySet;
    try {
      keySet = JsonWebKeySet.fromJson(jwksJson);
    } on Exception {
      throw const GatewayException('identity_jwks_invalid', 502);
    }
    if (keySet.keys.isEmpty) {
      throw const GatewayException('identity_jwks_invalid', 502);
    }

    final metadata = _OidcMetadata(keys: keySet);
    _cachedMetadata = metadata;
    _metadataExpiresAt = _clock().add(jwksCacheDuration);
    return metadata;
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers['accept'] = 'application/json, application/jwk-set+json';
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
    final contentType = response.headers['content-type']?.split(';').first.trim().toLowerCase();
    if (contentType != 'application/json' && contentType != 'application/jwk-set+json') {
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

    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map) throw const FormatException('Expected JSON object.');
      return Map<String, dynamic>.from(decoded);
    } on FormatException {
      throw const GatewayException('identity_response_invalid', 502);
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

class _OidcMetadata {
  const _OidcMetadata({required this.keys});

  final JsonWebKeySet keys;
}
