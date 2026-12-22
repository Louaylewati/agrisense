import 'dart:convert';

import 'package:agrisense/services/api_client.dart';
import 'package:agrisense/services/token_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const String baseUrl = 'http://test.local';

/// A valid 1x1 PNG, served as every submission photo.
final List<int> tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

typedef Handler = http.Response Function(http.Request request);

/// An in-memory stand-in for the Django API. Register handlers by
/// "METHOD /path/"; every request is recorded for assertions.
class FakeBackend {
  final Map<String, Handler> handlers = <String, Handler>{};
  final List<http.Request> requests = <http.Request>[];

  void on(String method, String path, Handler handler) => handlers['$method $path'] = handler;

  MockClient get client => MockClient((http.Request request) async {
        requests.add(request);
        final Handler? handler = handlers['${request.method} ${request.url.path}'];
        if (handler == null) return json(<String, String>{'detail': 'Not found.'}, 404);
        return handler(request);
      });

  ApiClient api({TokenStore? tokens}) =>
      ApiClient(baseUrl: baseUrl, tokens: tokens ?? MemoryTokenStore(), httpClient: client);

  List<http.Request> to(String method, String path) => requests
      .where((http.Request r) => r.method == method && r.url.path == path)
      .toList();
}

http.Response json(Object? body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: <String, String>{'content-type': 'application/json; charset=utf-8'},
    );

Map<String, dynamic> userJson({int id = 1, String role = 'farmer'}) => <String, dynamic>{
      'id': id,
      'username': 'fieldgrower',
      'email': 'grower@example.com',
      'first_name': 'Field Grower',
      'role': role,
    };

Map<String, dynamic> tokenResponse({
  String access = 'access-1',
  String refresh = 'refresh-1',
  String role = 'farmer',
}) =>
    <String, dynamic>{'access': access, 'refresh': refresh, 'user': userJson(role: role)};

Map<String, dynamic> submissionJson({
  int id = 7,
  String status = 'diagnosed',
  String predictionError = '',
  bool diagnosed = true,
  Map<String, dynamic>? correction,
  String? verifiedLabel,
  Map<String, dynamic>? lastMessage,
  String submittedAt = '2026-11-10T09:59:00Z',
}) =>
    <String, dynamic>{
      'id': id,
      'farmer': 1,
      'farmer_name': 'Field Grower',
      'crop': 2,
      'crop_name': 'Bean',
      'region': 3,
      'region_name': 'Nabeul, Tunisia',
      'image': '$baseUrl/api/submissions/$id/image/',
      'description': 'Brown spots on the leaves.',
      'latitude': null,
      'longitude': null,
      'status': status,
      'prediction_error': predictionError,
      'diagnosis': diagnosed
          ? <String, dynamic>{
              'id': 11,
              'predicted_class': 'Rust',
              'disease': 4,
              'confidence': 0.91,
              'scores': <String, double>{'Healthy': 0.03, 'Powdery': 0.06, 'Rust': 0.91},
              'advice': 'Remove infected leaves and apply a fungicide.',
              'model_version': 'efficientnet-b0',
              'inference_ms': 13.5,
              'created_at': '2026-11-10T10:00:00Z',
              'correction': correction,
            }
          : null,
      'verified_label': verifiedLabel,
      'submitted_at': submittedAt,
      'updated_at': '2026-11-10T10:00:00Z',
      'closed_at': null,
      'message_count': lastMessage == null ? 0 : 1,
      'last_message': lastMessage,
    };

Map<String, dynamic> messageJson(int id, {int sender = 1, String role = 'farmer', String body = 'Hello'}) =>
    <String, dynamic>{
      'id': id,
      'submission': 7,
      'sender': sender,
      'sender_name': role == 'farmer' ? 'Field Grower' : 'Dr Ben Ali',
      'sender_role': role,
      'body': body,
      'created_at': '2026-11-10T10:0$id:00Z',
    };
