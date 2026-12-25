import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jose/jose.dart';
import 'package:test/test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_gateway/tarsius_gateway.dart';
import 'package:tarsius_gateway_oidc/tarsius_gateway_oidc.dart';

void main() {
  final now = DateTime.utc(2026, 12, 21, 8);
  final expiry =
      now.add(const Duration(minutes: 5)).millisecondsSinceEpoch ~/ 1000;

  test('discovers issuer, verifies RS256 and resolves trusted principal',
      () async {
    final key = JsonWebKey.generate('RS256', keyBitLength: 2048);
    final directory = _Directory(_principal());
    final client = _client(_jwks(key, 'key-1'));
    final auth = _auth(client, directory, now);
    final token = await _signedToken(key, 'key-1', expiry);
    final result = await auth.authenticate(token);
    expect(result, same(directory.principal));
    expect(directory.issuer, 'https://id.example.test/');
    expect(directory.subject, 'subject-123');
    auth.close();
  });

  test('refreshes JWKS when an unknown kid signals key rotation', () async {
    final oldKey = JsonWebKey.generate('RS256', keyBitLength: 2048);
    final newKey = JsonWebKey.generate('RS256', keyBitLength: 2048);
    var jwksRequests = 0;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/.well-known/openid-configuration')) {
        return _json({
          'issuer': 'https://id.example.test/',
          'jwks_uri': 'https://id.example.test/keys',
        });
      }
      jwksRequests++;
      return _json({
        'keys': jwksRequests == 1
            ? [_publicJwk(oldKey, 'old-key')]
            : [_publicJwk(oldKey, 'old-key'), _publicJwk(newKey, 'new-key')],
      });
    });
    final directory = _Directory(_principal());
    final auth = _auth(client, directory, now);
    final result = await auth.authenticate(
      await _signedToken(newKey, 'new-key', expiry),
    );
    expect(result, same(directory.principal));
    expect(jwksRequests, 2);
    auth.close();
  });

  test('rejects wrong audience and invalid signatures', () async {
    final trustedKey = JsonWebKey.generate('RS256', keyBitLength: 2048);
    final otherKey = JsonWebKey.generate('RS256', keyBitLength: 2048);
    final directory = _Directory(_principal());
    final auth = _auth(_client(_jwks(trustedKey, 'key-1')), directory, now);
    expect(
      await auth.authenticate(
        await _signedToken(trustedKey, 'key-1', expiry, audience: 'other-api'),
      ),
      isNull,
    );
    expect(
      await auth.authenticate(await _signedToken(otherKey, 'key-1', expiry)),
      isNull,
    );
    expect(directory.subject, isNull);
    auth.close();
  });

  test('rejects none, HMAC and remote-key headers before fetching metadata',
      () async {
    var requests = 0;
    final client = MockClient((_) async {
      requests++;
      return _json({});
    });
    final auth = _auth(client, _Directory(null), now);
    expect(await auth.authenticate(_unsignedToken({'alg': 'none', 'kid': 'k'})),
        isNull);
    expect(
        await auth.authenticate(_unsignedToken({'alg': 'HS256', 'kid': 'k'})),
        isNull);
    expect(
        await auth.authenticate(_unsignedToken({
          'alg': 'RS256',
          'kid': 'k',
          'jku': 'https://attacker.example/keys',
        })),
        isNull);
    expect(requests, 0);
    auth.close();
  });

  test('rejects discovery issuer mismatch and insecure JWKS URI', () async {
    final signingKey = JsonWebKey.generate('RS256', keyBitLength: 2048);
    final token = await _signedToken(signingKey, 'key-1', expiry);
    final mismatch = _auth(
      MockClient((_) async => _json({
            'issuer': 'https://other.example/',
            'jwks_uri': 'https://id.example.test/keys',
          })),
      _Directory(null),
      now,
    );
    await expectLater(
      mismatch.authenticate(token),
      throwsA(isA<GatewayException>()
          .having((e) => e.code, 'code', 'identity_metadata_invalid')),
    );
    mismatch.close();

    final insecure = _auth(
      MockClient((_) async => _json({
            'issuer': 'https://id.example.test/',
            'jwks_uri': 'http://id.example.test/keys',
          })),
      _Directory(null),
      now,
    );
    await expectLater(
      insecure.authenticate(token),
      throwsA(isA<GatewayException>()
          .having((e) => e.code, 'code', 'identity_metadata_invalid')),
    );
    insecure.close();
  });

  test('does not trust role claims in a verified access token', () async {
    final key = JsonWebKey.generate('RS256', keyBitLength: 2048);
    final directory = _Directory(_principal());
    final auth = _auth(_client(_jwks(key, 'key-1')), directory, now);
    final token = await _signedToken(
      key,
      'key-1',
      expiry,
      extraClaims: {
        'roles': ['admin'],
        'assignments': [
          {'role': 'admin'}
        ]
      },
    );
    final result = await auth.authenticate(token);
    expect(result!.assignments.single.roleId, 'viewer');
    auth.close();
  });

  test('fails closed when discovery or JWKS service is unavailable', () async {
    final signingKey = JsonWebKey.generate('RS256', keyBitLength: 2048);
    final token = await _signedToken(signingKey, 'key-1', expiry);
    final auth = _auth(
      MockClient((_) async => http.Response('unavailable', 503)),
      _Directory(null),
      now,
    );
    await expectLater(
      auth.authenticate(token),
      throwsA(isA<GatewayException>()
          .having((e) => e.code, 'code', 'identity_provider_unavailable')),
    );
    auth.close();
  });

  test('requires HTTPS issuer and asymmetric allowlisted algorithms', () {
    expect(
      () => OidcJwksAuthenticator(
        issuer: Uri.parse('http://id.example.test/'),
        expectedAudience: 'tarsius-api',
        principals: _Directory(null),
      ),
      throwsArgumentError,
    );
    expect(
      () => OidcJwksAuthenticator(
        issuer: Uri.parse('https://id.example.test/'),
        expectedAudience: 'tarsius-api',
        principals: _Directory(null),
        allowedAlgorithms: const {'HS256'},
      ),
      throwsArgumentError,
    );
  });
}

Principal _principal() => const Principal(
      id: 'directory-user',
      displayName: 'Directory user',
      assignments: [RoleAssignment(roleId: 'viewer')],
    );

class _Directory implements GatewayPrincipalDirectory {
  _Directory(this.principal);
  final Principal? principal;
  String? issuer;
  String? subject;

  @override
  Future<Principal?> resolve(
      {required String issuer, required String subject}) async {
    this.issuer = issuer;
    this.subject = subject;
    return principal;
  }
}

OidcJwksAuthenticator _auth(
        http.Client client, _Directory directory, DateTime now) =>
    OidcJwksAuthenticator(
      issuer: Uri.parse('https://id.example.test/'),
      expectedAudience: 'tarsius-api',
      principals: directory,
      client: client,
      clock: () => now,
    );

MockClient _client(Map<String, dynamic> jwks) => MockClient((request) async {
      if (request.url.path.endsWith('/.well-known/openid-configuration')) {
        return _json({
          'issuer': 'https://id.example.test/',
          'jwks_uri': 'https://id.example.test/keys',
        });
      }
      if (request.url.path == '/keys') return _json(jwks);
      return http.Response('not found', 404);
    });

http.Response _json(Map<String, dynamic> value) => http.Response(
      jsonEncode(value),
      200,
      headers: {'content-type': 'application/json'},
    );

Map<String, dynamic> _jwks(JsonWebKey key, String kid) => {
      'keys': [_publicJwk(key, kid)]
    };

Map<String, dynamic> _publicJwk(JsonWebKey key, String kid) {
  final json = Map<String, dynamic>.from(key.toJson())
    ..remove('d')
    ..remove('p')
    ..remove('q')
    ..remove('dp')
    ..remove('dq')
    ..remove('qi')
    ..remove('oth')
    ..remove('k')
    ..['kid'] = kid
    ..['use'] = 'sig'
    ..['alg'] = 'RS256'
    ..['key_ops'] = ['verify'];
  return json;
}

Future<String> _signedToken(
  JsonWebKey privateKey,
  String kid,
  int expiry, {
  String audience = 'tarsius-api',
  Map<String, dynamic> extraClaims = const {},
}) async {
  final builder = JsonWebSignatureBuilder()
    ..jsonContent = {
      'iss': 'https://id.example.test/',
      'sub': 'subject-123',
      'aud': audience,
      'exp': expiry,
      'iat': expiry - 300,
      ...extraClaims,
    };
  builder.setProtectedHeader('typ', 'JWT');
  builder.setProtectedHeader('kid', kid);
  builder.addRecipient(privateKey, algorithm: 'RS256');
  return builder.build().toCompactSerialization();
}

String _unsignedToken(Map<String, dynamic> header) {
  final first = base64Url.encode(utf8.encode(jsonEncode(header)));
  final second =
      base64Url.encode(utf8.encode(jsonEncode({'sub': 'subject-123'})));
  return first + '.' + second + '.AA';
}
