import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'token_store.dart';

/// Why an API call failed, so screens can explain it in the app's language.
enum ApiErrorKind {
  network,
  timeout,
  sessionExpired,
  permission,
  notFound,
  tooLarge,
  throttled,
  server,
  unexpected,

  /// The server explained the problem itself (validation or business rule);
  /// [ApiException.message] holds its text.
  detail,

  /// Any other status, without an explanation from the server.
  other,
}

/// A failed API call.
///
/// [message] is an English description (the server's own text when it sent
/// one); screens translate [kind] instead unless it is [ApiErrorKind.detail].
class ApiException implements Exception {
  const ApiException(
    this.statusCode,
    this.message, {
    this.fieldErrors = const <String, String>{},
    this.kind = ApiErrorKind.other,
  });

  /// The HTTP status, or 0 when the server could not be reached at all.
  final int statusCode;
  final String message;
  final ApiErrorKind kind;

  /// Validation errors by field name (`email`, `password`, …), first message each.
  final Map<String, String> fieldErrors;

  bool get isNetworkError => statusCode == 0;
  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

/// A file to upload in a multipart request.
class UploadFile {
  const UploadFile({required this.field, required this.bytes, required this.filename});

  final String field;
  final Uint8List bytes;
  final String filename;
}

/// REST client for the Django backend (see `docs/API.md`).
///
/// Signs every request with `Authorization: Bearer <access>`. When the server
/// answers 401 it swaps the refresh token for a new pair once and replays the
/// request; if that fails too, the session is over: the tokens are cleared and
/// [onSessionExpired] fires so the app can return to the sign-in screen.
class ApiClient {
  ApiClient({
    required String baseUrl,
    required TokenStore tokens,
    http.Client? httpClient,
  })  : _baseUrl = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl,
        _store = tokens,
        _http = httpClient ?? http.Client();

  final String _baseUrl;
  final TokenStore _store;
  final http.Client _http;

  static const Duration _timeout = Duration(seconds: 20);
  static const Duration _uploadTimeout = Duration(seconds: 60);

  AuthTokens? _tokens;
  bool _tokensLoaded = false;
  Future<bool>? _refreshing;

  /// Called after the server rejected both the access and the refresh token.
  void Function()? onSessionExpired;

  String get baseUrl => _baseUrl;

  Future<bool> hasSession() async => (await _currentTokens()) != null;

  Future<void> saveTokens(AuthTokens tokens) async {
    _tokens = tokens;
    _tokensLoaded = true;
    await _store.write(tokens);
  }

  Future<void> clearTokens() async {
    _tokens = null;
    _tokensLoaded = true;
    await _store.clear();
  }

  Future<String?> refreshToken() async => (await _currentTokens())?.refresh;

  Future<dynamic> get(String path, {Map<String, String>? query}) {
    return _json(() => http.Request('GET', _uri(path, query)));
  }

  /// POST a JSON body. Set [authenticated] to false for sign-in and sign-up.
  Future<dynamic> post(String path, Map<String, dynamic> body, {bool authenticated = true}) {
    return _json(
      () => http.Request('POST', _uri(path))
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode(body),
      authenticated: authenticated,
    );
  }

  Future<dynamic> postMultipart(
    String path, {
    required Map<String, String> fields,
    required UploadFile file,
  }) {
    return _json(
      () => http.MultipartRequest('POST', _uri(path))
        ..fields.addAll(fields)
        ..files.add(
          http.MultipartFile.fromBytes(
            file.field,
            file.bytes,
            filename: file.filename,
            contentType: MediaType.parse(_imageType(file.filename)),
          ),
        ),
      timeout: _uploadTimeout,
    );
  }

  /// Raw bytes of a protected resource, such as a submission's photo.
  Future<Uint8List> getBytes(String pathOrUrl) async {
    final http.Response response = await _send(() => http.Request('GET', _uri(pathOrUrl)));
    return response.bodyBytes;
  }

  // --- internals -----------------------------------------------------------

  Uri _uri(String pathOrUrl, [Map<String, String>? query]) {
    final Uri uri = pathOrUrl.startsWith('http')
        ? Uri.parse(pathOrUrl)
        : Uri.parse('$_baseUrl$pathOrUrl');
    if (query == null || query.isEmpty) return uri;
    return uri.replace(queryParameters: <String, String>{...uri.queryParameters, ...query});
  }

  Future<AuthTokens?> _currentTokens() async {
    if (!_tokensLoaded) {
      _tokens = await _store.read();
      _tokensLoaded = true;
    }
    return _tokens;
  }

  Future<dynamic> _json(
    http.BaseRequest Function() build, {
    bool authenticated = true,
    Duration timeout = _timeout,
  }) async {
    final http.Response response = await _send(build, authenticated: authenticated, timeout: timeout);
    if (response.body.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw ApiException(
        response.statusCode,
        'The server sent an unexpected response.',
        kind: ApiErrorKind.unexpected,
      );
    }
  }

  /// Sends a request built fresh for each attempt (a request can only be sent once).
  Future<http.Response> _send(
    http.BaseRequest Function() build, {
    bool authenticated = true,
    Duration timeout = _timeout,
  }) async {
    http.Response response = await _attempt(build, authenticated, timeout);

    if (response.statusCode == 401 && authenticated && (await _currentTokens()) != null) {
      if (await _refresh()) {
        response = await _attempt(build, authenticated, timeout);
      } else {
        await clearTokens();
        onSessionExpired?.call();
        throw const ApiException(
          401,
          'Your session has expired. Please sign in again.',
          kind: ApiErrorKind.sessionExpired,
        );
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _errorFrom(response);
    }
    return response;
  }

  Future<http.Response> _attempt(
    http.BaseRequest Function() build,
    bool authenticated,
    Duration timeout,
  ) async {
    final http.BaseRequest request = build();
    request.headers['Accept'] = 'application/json';
    final AuthTokens? tokens = authenticated ? await _currentTokens() : null;
    if (tokens != null) {
      request.headers['Authorization'] = 'Bearer ${tokens.access}';
    }
    try {
      final http.StreamedResponse streamed = await _http.send(request).timeout(timeout);
      return await http.Response.fromStream(streamed).timeout(timeout);
    } on TimeoutException {
      throw const ApiException(
        0,
        'The AgriSense server is taking too long to answer. Try again.',
        kind: ApiErrorKind.timeout,
      );
    } on http.ClientException {
      // Both the mobile (IOClient) and browser clients report connection failures this way.
      throw const ApiException(
        0,
        'Cannot reach the AgriSense server. Check your connection.',
        kind: ApiErrorKind.network,
      );
    }
  }

  /// One refresh at a time: concurrent 401s all wait for the same attempt.
  Future<bool> _refresh() {
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  Future<bool> _doRefresh() async {
    final String? refresh = (await _currentTokens())?.refresh;
    if (refresh == null) return false;

    final http.Response response = await _attempt(
      () => http.Request('POST', _uri('/api/auth/token/refresh/'))
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode(<String, String>{'refresh': refresh}),
      false,
      _timeout,
    );
    if (response.statusCode != 200) return false;

    final Object? data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! Map || data['access'] is! String || data['refresh'] is! String) return false;
    await saveTokens(AuthTokens(access: data['access'] as String, refresh: data['refresh'] as String));
    return true;
  }

  static ApiException _errorFrom(http.Response response) {
    final int status = response.statusCode;
    Object? data;
    try {
      data = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      data = null;
    }

    final Map<String, String> fields = <String, String>{};
    String? message;
    if (data is Map) {
      for (final MapEntry<dynamic, dynamic> entry in data.entries) {
        final String? text = _firstMessage(entry.value);
        if (text == null) continue;
        if (entry.key == 'detail' || entry.key == 'non_field_errors') {
          message ??= text;
        } else {
          fields[entry.key.toString()] = text;
        }
      }
      message ??= fields.values.isEmpty ? null : fields.values.first;
    }

    if (message != null && status < 500) {
      return ApiException(status, message, fieldErrors: fields, kind: ApiErrorKind.detail);
    }
    final (ApiErrorKind kind, String text) = switch (status) {
      403 => (ApiErrorKind.permission, 'You do not have permission to do that.'),
      404 => (ApiErrorKind.notFound, 'This item could not be found.'),
      413 => (ApiErrorKind.tooLarge, 'That photo is too large to upload.'),
      429 => (ApiErrorKind.throttled, 'Too many attempts. Please wait a moment and try again.'),
      >= 500 => (ApiErrorKind.server, 'The AgriSense server ran into a problem. Try again later.'),
      _ => (ApiErrorKind.other, 'Something went wrong (error $status).'),
    };
    return ApiException(status, text, fieldErrors: fields, kind: kind);
  }

  static String? _firstMessage(Object? value) {
    if (value is String) return value;
    if (value is List && value.isNotEmpty) return _firstMessage(value.first);
    return null;
  }

  static String _imageType(String filename) {
    final String extension = filename.split('.').last.toLowerCase();
    return switch (extension) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
  }
}
