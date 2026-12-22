import 'dart:convert';
import 'dart:typed_data';

import 'package:agrisense/models/chat_message.dart';
import 'package:agrisense/models/submission.dart';
import 'package:agrisense/services/api_client.dart';
import 'package:agrisense/services/auth_controller.dart';
import 'package:agrisense/services/identity_service.dart';
import 'package:agrisense/services/settings_controller.dart';
import 'package:agrisense/services/submission_controller.dart';
import 'package:agrisense/services/token_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'fake_backend.dart';
import 'fake_identity.dart';

class RecordingHooks implements SessionHooks {
  final List<String> events = <String>[];

  @override
  Future<void> onSignedIn() async => events.add('signedIn');

  @override
  Future<void> onSigningOut() async => events.add('signingOut');
}

void main() {
  group('AuthController', () {
    test('email sign-in trades the Firebase token for AgriSense tokens', () async {
      final MemoryTokenStore store = MemoryTokenStore();
      final FakeIdentityService identity = FakeIdentityService();
      final FakeBackend backend = FakeBackend()
        ..on('POST', '/api/auth/token/firebase/', (http.Request r) {
          expect(jsonDecode(r.body), <String, String>{'id_token': 'firebase-id-token'});
          expect(r.headers['Authorization'], isNull);
          return json(tokenResponse());
        });
      final AuthController auth = AuthController(backend.api(tokens: store), identity);

      expect(await auth.signInWithEmail('grower@example.com', 'FieldNotes2026'), isTrue);

      expect(identity.calls, <String>['email:grower@example.com']);
      expect(auth.user?.displayName, 'Field Grower');
      expect(auth.provider, 'password');
      expect((await store.read())?.access, 'access-1');
      // The Firestore profile records the AgriSense account it belongs to.
      expect(identity.linkedProfiles, <String, int>{'uid-1': 1});
    });

    test('sign-up creates the Firebase account, then sends the name to the server', () async {
      final FakeIdentityService identity = FakeIdentityService();
      final FakeBackend backend = FakeBackend()
        ..on('POST', '/api/auth/token/firebase/', (http.Request r) {
          expect(jsonDecode(r.body), <String, String>{
            'id_token': 'firebase-id-token',
            'full_name': 'New Grower',
          });
          return json(tokenResponse(), 201);
        });
      final AuthController auth = AuthController(backend.api(), identity);

      final bool ok = await auth.signUp(
        fullName: ' New Grower ',
        email: 'new@example.com',
        password: 'FieldNotes2026',
      );

      expect(ok, isTrue);
      expect(identity.calls.single, 'signup: New Grower :new@example.com');
    });

    test('a Firebase refusal is reported and the server is not called', () async {
      final FakeIdentityService identity = FakeIdentityService()
        ..failNext = const IdentityException(IdentityError.invalidCredentials);
      final FakeBackend backend = FakeBackend();
      final AuthController auth = AuthController(backend.api(), identity);

      expect(await auth.signInWithEmail('grower@example.com', 'wrong'), isFalse);

      expect(auth.failure?.reason, AuthFailureReason.invalidCredentials);
      expect(backend.requests, isEmpty);
    });

    test('closing the Google account picker is not an error', () async {
      final FakeIdentityService identity = FakeIdentityService()
        ..failNext = const IdentityException(IdentityError.canceled);
      final AuthController auth = AuthController(FakeBackend().api(), identity);

      expect(await auth.signInWithGoogle(), isFalse);
      expect(auth.failure, isNull);
    });

    test('without Firebase configured, sign-in explains why', () async {
      final AuthController auth =
          AuthController(FakeBackend().api(), FakeIdentityService(available: false));

      expect(auth.signInAvailable, isFalse);
      expect(await auth.signInWithEmail('grower@example.com', 'x'), isFalse);
      expect(auth.failure?.reason, AuthFailureReason.notConfigured);
    });

    test('a server refusal keeps its message and ends the Firebase session', () async {
      final FakeIdentityService identity = FakeIdentityService();
      final FakeBackend backend = FakeBackend()
        ..on('POST', '/api/auth/token/firebase/', (_) => json(<String, String>{
              'detail': 'An AgriSense account already uses this email.',
            }, 409));
      final AuthController auth = AuthController(backend.api(), identity);

      expect(await auth.signInWithEmail('grower@example.com', 'FieldNotes2026'), isFalse);

      expect(auth.failure?.reason, AuthFailureReason.api);
      expect(auth.failure?.apiError?.message, 'An AgriSense account already uses this email.');
      expect(identity.signedIn, isNull);
    });

    test('agronomists and admins are refused, and their session is revoked', () async {
      for (final String role in <String>['agronomist', 'admin']) {
        final MemoryTokenStore store = MemoryTokenStore();
        final FakeIdentityService identity = FakeIdentityService();
        final FakeBackend backend = FakeBackend()
          ..on('POST', '/api/auth/token/firebase/', (_) => json(tokenResponse(role: role)))
          ..on('POST', '/api/auth/token/logout/', (_) => http.Response('', 204));
        final AuthController auth = AuthController(backend.api(tokens: store), identity);

        expect(await auth.signInWithGoogle(), isFalse, reason: role);

        expect(auth.isAuthenticated, isFalse);
        expect(auth.failure?.reason, AuthFailureReason.farmersOnly);
        expect(backend.to('POST', '/api/auth/token/logout/'), hasLength(1));
        expect(await store.read(), isNull);
        expect(identity.signedIn, isNull);
      }
    });

    test('a stored agronomist session is not restored', () async {
      final MemoryTokenStore store = MemoryTokenStore(const AuthTokens(access: 'a', refresh: 'r'));
      final FakeBackend backend = FakeBackend()
        ..on('GET', '/api/auth/me/', (_) => json(userJson(role: 'agronomist')))
        ..on('POST', '/api/auth/token/logout/', (_) => http.Response('', 204));
      final AuthController auth = AuthController(backend.api(tokens: store), FakeIdentityService());

      await auth.restoreSession();

      expect(auth.isAuthenticated, isFalse);
      expect(auth.failure?.reason, AuthFailureReason.farmersOnly);
      expect(await store.read(), isNull);
    });

    test('restores a stored session from /me', () async {
      final FakeBackend backend = FakeBackend()..on('GET', '/api/auth/me/', (_) => json(userJson()));
      final RecordingHooks hooks = RecordingHooks();
      final AuthController auth = AuthController(
        backend.api(tokens: MemoryTokenStore(const AuthTokens(access: 'a', refresh: 'r'))),
        FakeIdentityService(),
        hooks: hooks,
      );

      await auth.restoreSession();

      expect(auth.loading, isFalse);
      expect(auth.user?.id, 1);
      expect(hooks.events, <String>['signedIn']);
    });

    test('a Firebase session that outlived the server tokens signs in silently', () async {
      final FakeBackend backend = FakeBackend()
        ..on('POST', '/api/auth/token/firebase/', (_) => json(tokenResponse()));
      final AuthController auth =
          AuthController(backend.api(), FakeIdentityService(signedIn: identity()));

      await auth.restoreSession();

      expect(auth.user?.id, 1);
    });

    test('with no session anywhere, restoring signs nobody in and calls nothing', () async {
      final FakeBackend backend = FakeBackend();
      final AuthController auth = AuthController(backend.api(), FakeIdentityService());

      await auth.restoreSession();

      expect(auth.isAuthenticated, isFalse);
      expect(backend.requests, isEmpty);
    });

    test('logout unregisters the phone, revokes the token and signs out of Firebase', () async {
      final MemoryTokenStore store = MemoryTokenStore();
      final FakeIdentityService identity = FakeIdentityService();
      final RecordingHooks hooks = RecordingHooks();
      final FakeBackend backend = FakeBackend()
        ..on('POST', '/api/auth/token/firebase/', (_) => json(tokenResponse()))
        ..on('POST', '/api/auth/token/logout/', (_) => http.Response('', 204));
      final AuthController auth =
          AuthController(backend.api(tokens: store), identity, hooks: hooks);
      await auth.signInWithEmail('grower@example.com', 'FieldNotes2026');

      await auth.logout();

      final http.Request logout = backend.to('POST', '/api/auth/token/logout/').single;
      expect(jsonDecode(logout.body), <String, String>{'refresh': 'refresh-1'});
      expect(hooks.events, <String>['signedIn', 'signingOut']);
      expect(identity.signedIn, isNull);
      expect(auth.user, isNull);
      expect(await store.read(), isNull);
    });

    test('an expired session signs the user out with a reason', () async {
      final FakeBackend backend = FakeBackend()
        ..on('POST', '/api/auth/token/firebase/', (_) => json(tokenResponse()))
        ..on('GET', '/api/submissions/', (_) => json(<String, String>{'detail': 'expired'}, 401))
        ..on('POST', '/api/auth/token/refresh/', (_) => json(<String, String>{'detail': 'expired'}, 401));
      final ApiClient api = backend.api();
      final AuthController auth = AuthController(api, FakeIdentityService());
      final SubmissionController submissions = SubmissionController(api);
      await auth.signInWithEmail('grower@example.com', 'FieldNotes2026');

      await submissions.load();

      expect(auth.isAuthenticated, isFalse);
      expect(auth.failure?.reason, AuthFailureReason.sessionExpired);
    });

    test('password reset goes through Firebase', () async {
      final FakeIdentityService identity = FakeIdentityService();
      final AuthController auth = AuthController(FakeBackend().api(), identity);

      expect(await auth.sendPasswordReset('grower@example.com'), isTrue);
      expect(identity.calls, <String>['reset:grower@example.com']);

      identity.failNext = const IdentityException(IdentityError.network);
      expect(await auth.sendPasswordReset('grower@example.com'), isFalse);
      expect(auth.failure?.reason, AuthFailureReason.network);
    });
  });

  group('SettingsController', () {
    test('restores the saved theme and language', () async {
      final SettingsController settings = SettingsController(
        MemorySettingsStore(<String, String>{'agrisense.theme': 'dark', 'agrisense.locale': 'ar'}),
      );
      await settings.load();

      expect(settings.themeMode, ThemeMode.dark);
      expect(settings.locale, const Locale('ar'));
      expect(settings.languageCode, 'ar');
    });

    test('saves changes so they survive a restart', () async {
      final MemorySettingsStore store = MemorySettingsStore();
      final SettingsController settings = SettingsController(store);
      await settings.load();
      expect(settings.themeMode, ThemeMode.system);

      await settings.toggleTheme(Brightness.light);
      await settings.setLocale(const Locale('fr'));
      expect(store.values, <String, String>{'agrisense.theme': 'dark', 'agrisense.locale': 'fr'});

      final SettingsController reopened = SettingsController(store);
      await reopened.load();
      expect(reopened.themeMode, ThemeMode.dark);
      expect(reopened.locale, const Locale('fr'));

      await reopened.setThemeMode(ThemeMode.system);
      await reopened.setLocale(null);
      expect(store.values, isEmpty);
    });

    test('an unknown saved language falls back to the phone language', () async {
      final SettingsController settings =
          SettingsController(MemorySettingsStore(<String, String>{'agrisense.locale': 'de'}));
      await settings.load();
      expect(settings.locale, isNull);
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

      expect(controller.failure?.kind, ApiErrorKind.server);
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

    test('conversations are ordered by latest activity and follow the chat', () async {
      final FakeBackend backend = FakeBackend()
        ..on('GET', '/api/submissions/', (_) => json(<String, dynamic>{
              'next': null,
              'results': <Object>[
                submissionJson(id: 8, submittedAt: '2026-11-10T12:00:00Z'),
                submissionJson(id: 7, lastMessage: messageJson(1, body: 'Old question')),
              ],
            }))
        ..on('POST', '/api/submissions/7/messages/', (_) => json(<String, dynamic>{
              ...messageJson(2, body: 'Any news?'),
              'created_at': '2026-11-10T13:00:00Z',
            }, 201));
      final SubmissionController controller = controllerFor(backend);
      await controller.load();

      // #8 was submitted at noon; #7's last message is from 10:01.
      expect(controller.conversations.map((Submission s) => s.id), <int>[8, 7]);
      expect(controller.findById(7)?.messageCount, 1);

      await controller.sendMessage(7, 'Any news?');

      expect(controller.conversations.map((Submission s) => s.id), <int>[7, 8]);
      expect(controller.findById(7)?.lastMessage?.body, 'Any news?');
      expect(controller.findById(7)?.messageCount, 2);
    });
  });
}
