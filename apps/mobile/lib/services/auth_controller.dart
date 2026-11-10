import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import 'api_client.dart';
import 'token_store.dart';

/// Owns the signed-in account for the whole app.
///
/// Sign-in goes through the backend's mobile token endpoints; the tokens are
/// kept by [ApiClient] in secure storage, never the password.
class AuthController extends ChangeNotifier {
  AuthController(this._api) {
    _api.onSessionExpired = _onSessionExpired;
  }

  final ApiClient _api;

  AppUser? _user;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Map<String, String> _fieldErrors = const <String, String>{};

  AppUser? get user => _user;
  bool get loading => _loading;
  bool get busy => _busy;
  String? get error => _error;

  /// Server-side validation messages by field (`username`, `email`, `password`).
  Map<String, String> get fieldErrors => _fieldErrors;
  bool get isAuthenticated => _user != null;

  void clearError() {
    if (_error == null && _fieldErrors.isEmpty) return;
    _error = null;
    _fieldErrors = const <String, String>{};
    notifyListeners();
  }

  /// Resumes the stored session, if the server still accepts it.
  Future<void> restoreSession() async {
    _loading = true;
    notifyListeners();
    if (await _api.hasSession()) {
      try {
        _user = AppUser.fromJson(await _api.get('/api/auth/me/') as Map<String, dynamic>);
      } on ApiException catch (error) {
        // Offline: keep the tokens so the next launch can try again, but show sign-in.
        if (!error.isNetworkError) await _api.clearTokens();
        _error = error.isNetworkError ? error.message : null;
      }
    }
    _loading = false;
    notifyListeners();
  }

  /// [identifier] is a username or an email address.
  Future<bool> login(String identifier, String password) {
    return _authenticate(
      '/api/auth/token/',
      <String, dynamic>{'identifier': identifier.trim(), 'password': password},
    );
  }

  /// Creates a farmer account and signs it in.
  Future<bool> signup({
    required String username,
    required String fullName,
    required String email,
    required String password,
  }) {
    return _authenticate('/api/auth/token/register/', <String, dynamic>{
      'username': username.trim(),
      'first_name': fullName.trim(),
      'email': email.trim().toLowerCase(),
      'password': password,
    });
  }

  Future<void> logout() async {
    final String? refresh = await _api.refreshToken();
    if (refresh != null) {
      try {
        // Revokes the refresh token server-side; signing out works offline too.
        await _api.post('/api/auth/token/logout/', <String, dynamic>{'refresh': refresh},
            authenticated: false);
      } on ApiException {
        // Ignore: the local tokens are dropped either way.
      }
    }
    await _api.clearTokens();
    _user = null;
    _error = null;
    _fieldErrors = const <String, String>{};
    notifyListeners();
  }

  Future<bool> _authenticate(String path, Map<String, dynamic> body) async {
    _busy = true;
    _error = null;
    _fieldErrors = const <String, String>{};
    notifyListeners();
    try {
      final Map<String, dynamic> data =
          await _api.post(path, body, authenticated: false) as Map<String, dynamic>;
      await _api.saveTokens(
        AuthTokens(access: data['access'] as String, refresh: data['refresh'] as String),
      );
      _user = AppUser.fromJson(data['user'] as Map<String, dynamic>);
      return true;
    } on ApiException catch (error) {
      _error = error.message;
      _fieldErrors = error.fieldErrors;
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  void _onSessionExpired() {
    if (_user == null) return;
    _user = null;
    _error = 'Your session has expired. Please sign in again.';
    notifyListeners();
  }
}
