import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_gateway/tarsius_gateway.dart';
import 'package:tarsius_gateway_oauth/tarsius_gateway_oauth.dart';

void main() {
  final now = DateTime.utc(2026, 12, 20, 12);
  final expiry =
      now.add(const Duration(minutes: 5)).millisecondsSinceEpoch ~/ 1000;

  group('OAuth2IntrospectionAuthenticator', () {
    test(
        'maps a verified issuer/subject through the trusted principal directory',
        () async {
      final principal = Principal(
        id: 'user-1',
        displayName: 'Operator',
        assignments: const [
          RoleAssignment(roleId: 'viewer', organizationId: 'org-a')
        ],
      );
      final directory = _Directory(principal);
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.followRedirects, isFalse);
        expect(request.url, Uri.parse('https://id.example.test/introspect'));
        expect(request.headers['content-type'],
            contains('application/x-www-form-urlencoded'));
        expect(request.headers['authorization'], startsWith('Basic '));
        expect((request as http.Request).bodyFields['token'], 'opaque-token');
        return http.Response(
            jsonEncode({
              'active': true,
              'iss': 'https://id.example.test/',
              'aud': ['tarsius-api'],
              'sub': 'subject-123',
              'exp': expiry,
            }),
            200,
            headers: {'content-type': 'application/json'});
      });
      final auth = _auth(client, directory, now);
      expect(await auth.authenticate('opaque-token'), same(principal));
      expect(directory.issuer, 'https://id.example.test/');
      expect(directory.subject, 'subject-123');
    });

    test(
        'rejects inactive, wrong issuer, wrong audience, expired and not-yet-valid tokens',
        () async {
      final invalid = [
        {'active': false},
        {
          'active': true,
          'iss': 'https://evil.test/',
          'aud': 'tarsius-api',
          'sub': 's',
          'exp': expiry
        },
        {
          'active': true,
          'iss': 'https://id.example.test/',
          'aud': 'other-api',
          'sub': 's',
          'exp': expiry
        },
        {
          'active': true,
          'iss': 'https://id.example.test/',
          'aud': 'tarsius-api',
          'sub': 's',
          'exp': expiry - 600
        },
        {
          'active': true,
          'iss': 'https://id.example.test/',
          'aud': 'tarsius-api',
          'sub': 's',
          'exp': expiry,
          'nbf': expiry + 600
        },
      ];
      for (final claims in invalid) {
        final auth = _auth(
          MockClient((_) async => http.Response(jsonEncode(claims), 200,
              headers: {'content-type': 'application/json'})),
          _Directory(null),
          now,
        );
        expect(await auth.authenticate('token'), isNull);
      }
    });

    test('never trusts role claims from introspection response', () async {
      final principal = Principal(
        id: 'directory-user',
        displayName: 'Directory user',
        assignments: const [RoleAssignment(roleId: 'viewer')],
      );
      final auth = _auth(
        MockClient((_) async => http.Response(
            jsonEncode({
              'active': true,
              'iss': 'https://id.example.test/',
              'aud': 'tarsius-api',
              'sub': 'subject-123',
              'exp': expiry,
              'roles': ['admin'],
              'assignments': [
                {'role': 'admin'}
              ],
            }),
            200,
            headers: {'content-type': 'application/json'})),
        _Directory(principal),
        now,
      );
      final resolved = await auth.authenticate('token');
      expect(resolved, same(principal));
      expect(resolved!.assignments.single.roleId, 'viewer');
    });

    test('fails closed when introspection endpoint is unavailable', () async {
      final auth = _auth(
        MockClient((_) async => http.Response('unavailable', 503)),
        _Directory(null),
        now,
      );
      await expectLater(
        auth.authenticate('token'),
        throwsA(isA<GatewayException>()
            .having((e) => e.code, 'code', 'identity_provider_unavailable')),
      );
    });

    test('rejects malformed bearer values without calling the provider',
        () async {
      var called = false;
      final auth = _auth(
        MockClient((_) async {
          called = true;
          return http.Response('{}', 200,
              headers: {'content-type': 'application/json'});
        }),
        _Directory(null),
        now,
      );
      expect(await auth.authenticate('token with spaces'), isNull);
      expect(called, isFalse);
    });

    test('requires HTTPS except loopback development endpoints', () {
      expect(
        () => OAuth2IntrospectionAuthenticator(
          introspectionEndpoint: Uri.parse('http://id.example.test/introspect'),
          clientId: 'client',
          clientSecret: 'secret',
          expectedIssuer: 'https://id.example.test/',
          expectedAudience: 'tarsius-api',
          principals: _Directory(null),
        ),
        throwsArgumentError,
      );
    });
  });
}

OAuth2IntrospectionAuthenticator _auth(
  http.Client client,
  _Directory directory,
  DateTime now,
) =>
    OAuth2IntrospectionAuthenticator(
      introspectionEndpoint: Uri.parse('https://id.example.test/introspect'),
      clientId: 'tarsius-gateway',
      clientSecret: 'test-secret',
      expectedIssuer: 'https://id.example.test/',
      expectedAudience: 'tarsius-api',
      principals: directory,
      client: client,
      clock: () => now,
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
