import 'dart:convert';
import 'dart:typed_data';

import 'package:tarsius_auth/tarsius_auth.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String hex(Uint8List b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

const strong = 'correct horse battery';

void main() {
  test('PBKDF2-HMAC-SHA256 matches published vectors', () {
    expect(
      hex(pbkdf2Sha256('password', utf8.encode('salt'), 1)),
      '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b',
    );
    expect(
      hex(pbkdf2Sha256('password', utf8.encode('salt'), 2)),
      'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43',
    );
  });

  group('LocalAuthProvider', () {
    late InMemoryKeyValueStore data;
    late InMemoryKeyValueStore secrets;
    late DateTime now;
    late LocalAuthProvider auth;

    LocalAuthProvider make() => LocalAuthProvider(
      store: data,
      secrets: secrets,
      hasher: const PasswordHasher(iterations: 1000),
      clock: () => now,
    );

    setUp(() {
      data = InMemoryKeyValueStore();
      secrets = InMemoryKeyValueStore();
      now = DateTime.utc(2026, 12, 20, 9);
      auth = make();
    });

    Future<Session> setup() => auth.completeSetup(
      username: 'Ada',
      displayName: 'Ada L',
      password: strong,
    );

    test(
      'first run requires setup, with a password policy and no default account',
      () async {
        expect(await auth.needsSetup(), isTrue);
        await expectLater(
          auth.completeSetup(
            username: 'ada',
            displayName: '',
            password: 'short',
          ),
          throwsA(isA<AuthException>()),
        );
        final s = await setup();
        expect(s.principal.assignments.single.roleId, 'admin');
        expect(await auth.needsSetup(), isFalse);
        await expectLater(
          setup(),
          throwsA(isA<AuthException>()),
          reason: 'setup only once',
        );
        expect(data.data[LocalAuthProvider.usersKey], isNot(contains(strong)));
      },
    );

    test(
      'sign-in is case-insensitive on username and gives one generic error',
      () async {
        await setup();
        expect(
          (await auth.signIn(
            username: 'ADA',
            password: strong,
          )).principal.displayName,
          'Ada L',
        );
        for (final bad in [('ada', 'wrong-password-1'), ('nobody', strong)]) {
          await expectLater(
            auth.signIn(username: bad.$1, password: bad.$2),
            throwsA(
              isA<AuthException>().having(
                (e) => e.message,
                'message',
                'Invalid username or password.',
              ),
            ),
          );
        }
      },
    );

    test('five failures lock the account until the delay passes', () async {
      await setup();
      for (var i = 0; i < 5; i++) {
        await expectLater(
          auth.signIn(username: 'ada', password: 'nope-nope-nope'),
          throwsA(isA<AuthException>()),
        );
      }
      await expectLater(
        auth.signIn(username: 'ada', password: strong),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('Too many'),
          ),
        ),
      );
      now = now.add(const Duration(seconds: 31));
      expect(
        (await auth.signIn(username: 'ada', password: strong)).token,
        isNotEmpty,
      );
    });

    test('sessions restore, expire and end on sign-out', () async {
      final s = await setup();
      expect((await auth.restore())!.token, s.token);
      await auth.signOut();
      expect(await auth.restore(), isNull);

      await auth.signIn(username: 'ada', password: strong);
      now = now.add(const Duration(hours: 9));
      expect(await auth.restore(), isNull);
    });

    test('role changes apply when the session is restored', () async {
      final admin = await setup();
      final viewer = await auth.create(
        username: 'vic',
        displayName: 'Vic',
        password: strong,
        assignments: const [RoleAssignment(roleId: 'viewer')],
      );
      await auth.signIn(username: 'vic', password: strong);
      await auth.update(
        viewer.id,
        displayName: 'Vic',
        assignments: const [RoleAssignment(roleId: 'developer')],
        disabled: false,
      );
      final restored = await auth.restore();
      expect(restored!.principal.assignments.single.roleId, 'developer');
      expect(admin.principal.id, isNot(viewer.id));
    });

    test(
      'the last administrator cannot be disabled, demoted or deleted',
      () async {
        final admin = await setup();
        for (final attempt in [
          () => auth.update(
            admin.principal.id,
            displayName: 'x',
            assignments: const [RoleAssignment(roleId: 'admin')],
            disabled: true,
          ),
          () => auth.update(
            admin.principal.id,
            displayName: 'x',
            assignments: const [RoleAssignment(roleId: 'viewer')],
            disabled: false,
          ),
          () => auth.delete(admin.principal.id),
        ]) {
          await expectLater(attempt(), throwsA(isA<AuthException>()));
        }
      },
    );

    test(
      'disabled users cannot sign in; duplicate usernames and weak passwords are rejected',
      () async {
        await setup();
        final u = await auth.create(
          username: 'bob',
          displayName: 'Bob',
          password: strong,
          assignments: const [RoleAssignment(roleId: 'viewer')],
        );
        await auth.update(
          u.id,
          displayName: 'Bob',
          assignments: u.assignments,
          disabled: true,
        );
        await expectLater(
          auth.signIn(username: 'bob', password: strong),
          throwsA(isA<AuthException>()),
        );
        await expectLater(
          auth.create(
            username: 'BOB',
            displayName: '',
            password: strong,
            assignments: const [],
          ),
          throwsA(isA<AuthException>()),
        );
        await expectLater(
          auth.setPassword(u.id, 'short'),
          throwsA(isA<AuthException>()),
        );
      },
    );

    test(
      'a corrupt user store is reported, never treated as first run',
      () async {
        data.data[LocalAuthProvider.usersKey] = '{broken';
        await expectLater(auth.needsSetup(), throwsA(isA<AuthException>()));
      },
    );
  });

  group('RemoteAuthProvider', () {
    Map<String, dynamic> principal() => {
      'id': 'u1',
      'displayName': 'Remote Ada',
      'assignments': [
        {'role': 'ops', 'application': 'gamelan'},
      ],
    };

    test(
      'signs in, stores only a token, and restores through the server',
      () async {
        final secrets = InMemoryKeyValueStore();
        final client = MockClient((req) async {
          if (req.url.path == '/auth/login') {
            return http.Response(
              jsonEncode({'token': 't-1', 'principal': principal()}),
              200,
            );
          }
          if (req.url.path == '/auth/session' &&
              req.headers['Authorization'] == 'Bearer t-1') {
            return http.Response(jsonEncode({'principal': principal()}), 200);
          }
          return http.Response('', 401);
        });
        final auth = RemoteAuthProvider(
          baseUrl: Uri.parse('https://obs.example.com'),
          secrets: secrets,
          client: client,
        );
        final s = await auth.signIn(username: 'ada', password: 'x');
        expect(s.principal.assignments.single.applicationId, 'gamelan');
        expect(
          secrets.data[RemoteAuthProvider.tokenKey],
          isNot(contains('password')),
        );
        expect((await auth.restore())!.principal.displayName, 'Remote Ada');
      },
    );

    test(
      'maps 401 to a friendly error and drops a rejected stored token',
      () async {
        final secrets = InMemoryKeyValueStore()
          ..data[RemoteAuthProvider.tokenKey] = jsonEncode({'token': 'old'});
        final auth = RemoteAuthProvider(
          baseUrl: Uri.parse('https://obs.example.com'),
          secrets: secrets,
          client: MockClient((_) async => http.Response('', 401)),
        );
        await expectLater(
          auth.signIn(username: 'a', password: 'b'),
          throwsA(isA<AuthException>()),
        );
        expect(await auth.restore(), isNull);
        expect(secrets.data, isEmpty);
      },
    );
  });

  test(
    'access follows the session: viewers browse, admins administer, signed-out sees nothing',
    () async {
      final auth = StaticAuthProvider(
        const Principal(
          id: 'v',
          displayName: 'V',
          assignments: [
            RoleAssignment(roleId: 'viewer', applicationId: 'gamelan'),
          ],
        ),
      );
      final container = ProviderContainer(
        overrides: [
          ...authOverrides,
          authProviderProvider.overrideWithValue(auth),
        ],
      );
      addTearDown(container.dispose);

      expect(
        container.read(accessCheckerProvider).can(Permission.dashboardsRead),
        isFalse,
        reason: 'not signed in yet',
      );
      container.read(authStateProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(container.read(authStateProvider), isA<AuthSignedIn>());

      final access = container.read(accessCheckerProvider);
      const prod = TarsiusScope(
        organizationId: 'default',
        applicationId: 'gamelan',
        environmentId: 'production',
      );
      expect(access.can(Permission.dashboardsRead, scope: prod), isTrue);
      expect(access.can(Permission.explore, scope: prod), isFalse);
      expect(
        access.can(
          Permission.dashboardsRead,
          scope: prod.copyWith(applicationId: 'syirkah'),
        ),
        isFalse,
      );
      expect(access.can(Permission.usersManage), isFalse);

      await container.read(authStateProvider.notifier).signOut();
      expect(
        container
            .read(accessCheckerProvider)
            .can(Permission.dashboardsRead, scope: prod),
        isFalse,
      );
      expect(
        container.read(auditProvider).map((e) => e.action),
        contains('auth.sign_out'),
      );
    },
  );
}
