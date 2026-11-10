import 'dart:convert';

import 'package:http/http.dart' as http;

/// Thin REST client for the Django backend described in the specification.
///
/// The demo build uses the on-device `LocalStore`; once the backend is
/// deployed, point `API_BASE_URL` at it and route the controllers through this
/// client. Keeping the client here documents the expected API shape:
///
/// * `POST /api/auth/register`, `POST /api/auth/login`
/// * `GET/PATCH /api/auth/me`
/// * `POST/GET /api/submissions`
/// * `GET/POST /api/submissions/<id>/messages`
class ApiClient {
  ApiClient({required this.baseUrl, this.token});

  final String baseUrl;
  String? token;

  Map<String, String> get _headers => <String, String>{
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final http.Response response = await http.post(
      Uri.parse('$baseUrl$path'),
      headers: _headers,
      body: jsonEncode(body),
    );
    return _decodeObject(response);
  }

  Future<Map<String, dynamic>> get(String path) async {
    final http.Response response = await http.get(
      Uri.parse('$baseUrl$path'),
      headers: _headers,
    );
    return _decodeObject(response);
  }

  Future<List<dynamic>> getList(String path) async {
    final http.Response response = await http.get(
      Uri.parse('$baseUrl$path'),
      headers: _headers,
    );
    _ensureSuccess(response);
    final Object? decoded = jsonDecode(response.body);
    if (decoded is List) return decoded;
    throw const FormatException('Expected a JSON list');
  }

  Map<String, dynamic> _decodeObject(http.Response response) {
    _ensureSuccess(response);
    final Object? decoded = jsonDecode(response.body);
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    throw const FormatException('Expected a JSON object');
  }

  void _ensureSuccess(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(response.statusCode, response.body);
    }
  }
}

class ApiException implements Exception {
  ApiException(this.statusCode, this.body);

  final int statusCode;
  final String body;

  @override
  String toString() => 'ApiException($statusCode): $body';
}
