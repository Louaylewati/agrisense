import 'dart:convert';
import 'dart:typed_data';

import 'package:agrisense/models/chat_message.dart';
import 'package:agrisense/models/submission.dart';
import 'package:agrisense/services/auth_controller.dart';
import 'package:agrisense/services/submission_controller.dart';
import 'package:agrisense/services/token_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'fake_backend.dart';

void main() {
  group('AuthController', () {
    test('login stores the tokens and the signed-in user', () async {
      final MemoryTokenStore store = MemoryTokenStore();
      final FakeBackend backend = FakeBackend()
        ..on('POST', '/api/auth/token/', (http.Request r) {
          expect(jsonDecode(r.body), <String, String>{'identifier': 'grower@example.com', 'password': 'FieldNotes!2026'});
          return json(tokenResponse());
        });
      final AuthController auth = AuthController(backend.api(tokens: store));

      expect(await auth.login('  grower@example.com ', 'FieldNotes!2026'), isTrue);

      expect(auth.user?.username, 'fieldgrower');
      expect(auth.user?.displayName, 'Field Grower');
      expect((await store.read())?.access, 'access-1');
    });

    test('a failed login shows the server message and stores nothing', () async {
      final MemoryTokenStore store = MemoryTokenStore();
      final FakeBackend backend = FakeBackend()
        ..on('POST', '/api/auth/token/', (_) => json(<String, String>{'detail': 'Invalid username/email or password.'}, 401));
      final AuthController auth = AuthController(backend.api(tokens: store));

      expect(await auth.login('grower', 'wrong'), isFalse);

      expect(auth.error, 'Invalid username/email or password.');
      expect(auth.isAuthenticated, isFalse);
      expect(await store.read(), isNull);
    });

    test('signup sends the account fields and keeps field errors', () async {
      final FakeBackend backend = FakeBackend()
        ..on('POST', '/api/auth/token/register/', (http.Request r) {
          expect(jsonDecode(r.body), <String, String>{
            'username': 'newgrower',
            'first_name': 'New Grower',
            'email': 'new@example.com',
            'password': 'FieldNotes!2026',
          });
          return json(<String, dynamic>{'username': <String>['This username is already taken.']}, 400);
        });
      final AuthController auth = AuthController(backend.api());

      final bool ok = await auth.signup(
        username: 'newgrower',
        fullName: 'New Grower',
        email: 'New@Example.com',
        password: 'FieldNotes!2026',
      );

      expect(ok, isFalse);
      expect(auth.fieldErrors['username'], 'This username is already taken.');
    });

    test('agronomists and admins are refused, and their session is revoked', () async {
      for (final String role in <String>['agronomist', 'admin']) {
        final MemoryTokenStore store = MemoryTokenStore();
        final FakeBackend backend = FakeBackend()
          ..on('POST', '/api/auth/token/', (_) => json(<String, dynamic>{
                ...tokenResponse(),
                'user': userJson(role: role),
              }))
          ..on('POST', '/api/auth/token/logout/', (_) => http.Response('', 204));
        final AuthController auth = AuthController(backend.api(tokens: store));

        expect(await auth.login('reviewer', 'FieldNotes!2026'), isFalse, reason: role);

        expect(auth.isAuthenticated, isFalse);
        expect(auth.error, AuthController.farmersOnlyMessage);
        expect(backend.to('POST', '/api/auth/token/logout/'), hasLength(1));
        expect(await store.read(), isNull);
      }
    });

    test('a stored agronomist session is not restored', () async {
      final MemoryTokenStore store = MemoryTokenStore(const AuthTokens(access: 'a', refresh: 'r'));
      final FakeBackend backend = FakeBackend()
        ..on('GET', '/api/auth/me/', (_) => json(userJson(role: 'agronomist')))
        ..on('POST', '/api/auth/token/logout/', (_) => http.Response('', 204));
      final AuthController auth = AuthController(backend.api(tokens: store));

      await auth.restoreSession();

      expect(auth.isAuthenticated, isFalse);
      expect(auth.error, AuthController.farmersOnlyMessage);
      expect(await store.read(), isNull);
    });

    test('restores a stored session from /me', () async {
      final FakeBackend backend = FakeBackend()..on('GET', '/api/auth/me/', (_) => json(userJson()));
      final AuthController auth = AuthController(
        backend.api(tokens: MemoryTokenStore(const AuthTokens(access: 'a', refresh: 'r'))),
      );

      await auth.restoreSession();

      expect(auth.loading, isFalse);
      expect(auth.user?.id, 1);
    });

    test('without stored tokens, restoring signs nobody in and calls nothing', () async {
      final FakeBackend backend = FakeBackend();
      final AuthController auth = AuthController(backend.api());

      await auth.restoreSession();

      expect(auth.isAuthenticated, isFalse);
      expect(backend.requests, isEmpty);
    });

    test('logout revokes the refresh token and forgets the session', () async {
      final MemoryTokenStore store = MemoryTokenStore();
      final FakeBackend backend = FakeBackend()
        ..on('POST', '/api/auth/token/', (_) => json(tokenResponse()))
        ..on('POST', '/api/auth/token/logout/', (_) => http.Response('', 204));
      final AuthController auth = AuthController(backend.api(tokens: store));
      await auth.login('grower', 'FieldNotes!2026');

      await auth.logout();

      final http.Request logout = backend.to('POST', '/api/auth/token/logout/').single;
      expect(jsonDecode(logout.body), <String, String>{'refresh': 'refresh-1'});
      expect(auth.user, isNull);
      expect(await store.read(), isNull);
    });

    test('an expired session signs the user out with a message', () async {
      final FakeBackend backend = FakeBackend()
        ..on('POST', '/api/auth/token/', (_) => json(tokenResponse()))
        ..on('GET', '/api/submissions/', (_) => json(<String, String>{'detail': 'expired'}, 401))
        ..on('POST', '/api/auth/token/refresh/', (_) => json(<String, String>{'detail': 'expired'}, 401));
      final api = backend.api();
      final AuthController auth = AuthController(api);
      final SubmissionController submissions = SubmissionController(api);
      await auth.login('grower', 'FieldNotes!2026');

      await submissions.load();

      expect(auth.isAuthenticated, isFalse);
      expect(auth.error, contains('session has expired'));
    });
  });

  group('SubmissionController', () {
    SubmissionController controllerFor(FakeBackend backend) => SubmissionController(
          backend.api(tokens: MemoryTokenStore(const AuthTokens(access: 'a', refresh: 'r'))),
        );

    test('loads every page of submissions and counts them by status', () async {
      final FakeBackend backend = FakeBackend()
        ..on('GET', '/api/submissions/', (http.Request r) {
          if (r.url.queryParameters['page'] == '2') {
            return json(<String, dynamic>{
              'next': null,
              'results': <Object>[submissionJson(id: 3, status: 'reviewed', verifiedLabel: 'Powdery')],
            });
          }
          return json(<String, dynamic>{
            'next': '$baseUrl/api/submissions/?page=2',
            'results': <Object>[
              submissionJson(id: 5, status: 'submitted', diagnosed: false),
              submissionJson(id: 4),
            ],
          });
        });
      final SubmissionController controller = controllerFor(backend);

      await controller.load();

      expect(controller.submissions.map((Submission s) => s.id), <int>[5, 4, 3]);
      expect(controller.awaitingCount, 1);
      expect(controller.diagnosedCount, 1);
      expect(controller.reviewedCount, 1);
      expect(controller.loaded, isTrue);
    });

    test('a failed load keeps the error for the screens', () async {
      final FakeBackend backend = FakeBackend()
        ..on('GET', '/api/submissions/', (_) => json(<String, String>{'detail': 'Server error'}, 500));
      final SubmissionController controller = controllerFor(backend);

      await controller.load();

      expect(controller.error, 'Server error');
      expect(controller.loading, isFalse);
    });

    test('creating a submission uploads the photo and fields, then lists it first', () async {
      final FakeBackend backend = FakeBackend()
        ..on('POST', '/api/submissions/', (_) => json(submissionJson(id: 9, status: 'submitted', diagnosed: false), 201));
      final SubmissionController controller = controllerFor(backend);

      final Submission created = await controller.create(
        cropId: 2,
        regionId: 3,
        description: '  Spots  ',
        imageBytes: Uint8List.fromList(tinyPng),
        filename: 'leaf.jpg',
      );

      expect(created.awaitingModel, isTrue);
      expect(controller.submissions.first.id, 9);
      final String body = latin1.decode(backend.requests.single.bodyBytes);
      expect(body, contains('name="crop"\r\n\r\n2'));
      expect(body, contains('name="region"\r\n\r\n3'));
      expect(body, contains('name="description"\r\n\r\nSpots'));
      expect(body, contains('name="image"; filename="leaf.jpg"'));
    });

    test('refresh replaces the stored copy of a submission', () async {
      String status = 'submitted';
      final FakeBackend backend = FakeBackend()
        ..on('POST', '/api/submissions/', (_) => json(submissionJson(id: 9, status: 'submitted', diagnosed: false), 201))
        ..on('GET', '/api/submissions/9/', (_) => json(submissionJson(id: 9, status: status, diagnosed: status != 'submitted')));
      final SubmissionController controller = controllerFor(backend);
      await controller.create(cropId: 2, description: '', imageBytes: Uint8List.fromList(tinyPng), filename: 'a.png');

      status = 'diagnosed';
      await controller.refresh(9);

      expect(controller.findById(9)?.diagnosis?.predictedClass, 'Rust');
      expect(controller.total, 1);
    });

    test('reads chat threads incrementally and sends messages', () async {
      final FakeBackend backend = FakeBackend()
        ..on('GET', '/api/submissions/7/messages/', (http.Request r) {
          return r.url.queryParameters['after'] == '1'
              ? json(<Object>[messageJson(2, sender: 5, role: 'agronomist', body: 'Spray at dusk.')])
              : json(<Object>[messageJson(1)]);
        })
        ..on('POST', '/api/submissions/7/messages/', (http.Request r) {
          expect(jsonDecode(r.body), <String, String>{'body': 'Thanks!'});
          return json(messageJson(3, body: 'Thanks!'), 201);
        });
      final SubmissionController controller = controllerFor(backend);

      final List<ChatMessage> first = await controller.messages(7);
      final List<ChatMessage> newer = await controller.messages(7, after: first.last.id);
      final ChatMessage sent = await controller.sendMessage(7, ' Thanks! ');

      expect(first.single.body, 'Hello');
      expect(newer.single.isExpert, isTrue);
      expect(sent.id, 3);
    });
  });
}
