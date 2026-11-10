import 'dart:convert';
import 'dart:typed_data';

import 'package:agrisense/services/api_client.dart';
import 'package:agrisense/services/token_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fake_backend.dart';

void main() {
  group('ApiClient', () {
    test('signs requests with the stored access token', () async {
      final FakeBackend backend = FakeBackend()..on('GET', '/api/auth/me/', (_) => json(userJson()));
      final ApiClient api = backend.api(
        tokens: MemoryTokenStore(const AuthTokens(access: 'a1', refresh: 'r1')),
      );

      await api.get('/api/auth/me/');

      expect(backend.requests.single.headers['Authorization'], 'Bearer a1');
    });

    test('does not send a token to sign-in endpoints', () async {
      final FakeBackend backend = FakeBackend()..on('POST', '/api/auth/token/', (_) => json(tokenResponse()));
      final ApiClient api = backend.api(
        tokens: MemoryTokenStore(const AuthTokens(access: 'a1', refresh: 'r1')),
      );

      await api.post('/api/auth/token/', <String, dynamic>{}, authenticated: false);

      expect(backend.requests.single.headers.containsKey('Authorization'), isFalse);
    });

    test('refreshes an expired access token once and replays the request', () async {
      final MemoryTokenStore store = MemoryTokenStore(const AuthTokens(access: 'old', refresh: 'r1'));
      final FakeBackend backend = FakeBackend()
        ..on('GET', '/api/auth/me/', (http.Request r) {
          return r.headers['Authorization'] == 'Bearer new'
              ? json(userJson())
              : json(<String, String>{'detail': 'Token expired'}, 401);
        })
        ..on('POST', '/api/auth/token/refresh/', (http.Request r) {
          expect(jsonDecode(r.body), <String, String>{'refresh': 'r1'});
          return json(tokenResponse(access: 'new', refresh: 'r2'));
        });
      final ApiClient api = backend.api(tokens: store);

      final Object? me = await api.get('/api/auth/me/');

      expect((me as Map<String, dynamic>)['username'], 'fieldgrower');
      expect(backend.to('POST', '/api/auth/token/refresh/'), hasLength(1));
      final AuthTokens? saved = await store.read();
      expect(saved?.access, 'new');
      expect(saved?.refresh, 'r2');
    });

    test('ends the session when the refresh token is rejected too', () async {
      final MemoryTokenStore store = MemoryTokenStore(const AuthTokens(access: 'old', refresh: 'r1'));
      final FakeBackend backend = FakeBackend()
        ..on('GET', '/api/submissions/', (_) => json(<String, String>{'detail': 'expired'}, 401))
        ..on('POST', '/api/auth/token/refresh/', (_) => json(<String, String>{'detail': 'Session expired.'}, 401));
      final ApiClient api = backend.api(tokens: store);
      int expired = 0;
      api.onSessionExpired = () => expired++;

      await expectLater(
        api.get('/api/submissions/'),
        throwsA(isA<ApiException>().having((ApiException e) => e.statusCode, 'status', 401)),
      );

      expect(expired, 1);
      expect(await store.read(), isNull);
    });

    test('turns DRF validation errors into a message and per-field errors', () async {
      final FakeBackend backend = FakeBackend()
        ..on('POST', '/api/auth/token/register/', (_) => json(<String, dynamic>{
              'email': <String>['An account with this email already exists.'],
              'password': <String>['This password is too common.'],
            }, 400));
      final ApiClient api = backend.api();

      final ApiException error = await api
          .post('/api/auth/token/register/', <String, dynamic>{}, authenticated: false)
          .then<ApiException>((_) => fail('should throw'), onError: (Object e) => e as ApiException);

      expect(error.statusCode, 400);
      expect(error.message, 'An account with this email already exists.');
      expect(error.fieldErrors['password'], 'This password is too common.');
    });

    test('uses the detail message of other errors', () async {
      final FakeBackend backend = FakeBackend()
        ..on('POST', '/api/auth/token/', (_) => json(<String, String>{'detail': 'Invalid username/email or password.'}, 401));
      final ApiClient api = backend.api();

      await expectLater(
        api.post('/api/auth/token/', <String, dynamic>{}, authenticated: false),
        throwsA(isA<ApiException>().having((ApiException e) => e.message, 'message', 'Invalid username/email or password.')),
      );
    });

    test('reports an unreachable server as a network error', () async {
      final ApiClient api = ApiClient(
        baseUrl: baseUrl,
        tokens: MemoryTokenStore(),
        httpClient: MockClient((_) async => throw http.ClientException('Connection refused')),
      );

      await expectLater(
        api.get('/api/crops/'),
        throwsA(isA<ApiException>().having((ApiException e) => e.isNetworkError, 'network', isTrue)),
      );
    });

    test('uploads files as multipart with an image content type', () async {
      final ApiClient api = ApiClient(
        baseUrl: baseUrl,
        tokens: MemoryTokenStore(const AuthTokens(access: 'a1', refresh: 'r1')),
        httpClient: MockClient((http.Request request) async {
          expect(request.headers['content-type'], startsWith('multipart/form-data'));
          final String body = latin1.decode(request.bodyBytes);
          expect(body, contains('name="crop"'));
          expect(body, contains('filename="leaf.png"'));
          expect(body.toLowerCase(), contains('content-type: image/png'));
          return json(submissionJson(), 201);
        }),
      );

      await api.postMultipart(
        '/api/submissions/',
        fields: <String, String>{'crop': '2'},
        file: UploadFile(field: 'image', bytes: Uint8List.fromList(tinyPng), filename: 'leaf.png'),
      );
    });
  });
}
