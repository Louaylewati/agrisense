import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import 'api_client.dart';
import 'identity_service.dart';
import 'token_store.dart';

enum AuthFailureReason {
  invalidCredentials,
  emailInUse,
  weakPassword,
  invalidEmail,
  userDisabled,
  tooManyRequests,
  network,
  google,
  notConfigured,
  farmersOnly,
  sessionExpired,

  /// The AgriSense server refused the sign-in; see [AuthFailure.apiError].
  api,
  unknown,
}

class AuthFailure {
  const AuthFailure(this.reason, [this.apiError]);

  final AuthFailureReason reason;
  final ApiException? apiError;

  @override
  String toString() => 'AuthFailure($reason${apiError == null ? '' : ', ${apiError!.message}'})';
}

/// Things that must happen when a farmer signs in or out, such as registering
/// the phone for push notifications.
abstract class SessionHooks {
  Future<void> onSignedIn();
  Future<void> onSigningOut();
}

/// Owns the signed-in account for the whole app.
///
/// Sign-in happens with Firebase Authentication (email/password or Google).
/// The Firebase ID token is then exchanged at `/api/auth/token/firebase/` for
/// AgriSense's own token pair, which [ApiClient] keeps in secure storage and
/// uses for every other call. The server creates the farmer account in its
/// database on the first sign-in.
///
/// The app is for farmers only: agronomists and admins work from the web
/// dashboard, so their sessions are refused (and revoked) here.
class AuthController extends ChangeNotifier {
  AuthController(this._api, this._identity, {this.hooks}) {
    _api.onSessionExpired = _onSessionExpired;
  }

  final ApiClient _api;
  final IdentityService _identity;
  SessionHooks? hooks;

  AppUser? _user;
  String _provider = 'password';
  bool _loading = true;
  bool _busy = false;
  AuthFailure? _failure;

  AppUser? get user => _user;
  bool get loading => _loading;
  bool get busy => _busy;
  AuthFailure? get failure => _failure;
  bool get isAuthenticated => _user != null;

  /// `password` or `google.com`: how the farmer signed in this time.
  String get provider => _provider;

  /// Firebase is configured in this build.
  bool get signInAvailable => _identity.available;

  void clearError() {
    if (_failure == null) return;
    _failure = null;
    notifyListeners();
  }

  /// Resumes the stored session if the server still accepts it, or signs in
  /// again silently with a Firebase session that outlived the server tokens.
  Future<void> restoreSession() async {
    _loading = true;
    notifyListeners();
    try {
      if (await _api.hasSession()) {
        try {
          final AppUser user =
              AppUser.fromJson(await _api.get('/api/auth/me/') as Map<String, dynamic>);
          if (user.isFarmer) {
            _user = user;
          } else {
            await _endSession();
            _failure = const AuthFailure(AuthFailureReason.farmersOnly);
          }
        } on ApiException catch (error) {
          // Offline: keep the tokens so the next launch can try again, but show sign-in.
          if (!error.isNetworkError) await _api.clearTokens();
          if (error.isNetworkError) _failure = AuthFailure(AuthFailureReason.api, error);
        }
      }
      if (_user == null && _failure == null) {
        final Identity? identity = await _identity.current();
        if (identity != null) await _exchange(identity);
      }
    } finally {
      _loading = false;
      notifyListeners();
    }
    if (_user != null) await hooks?.onSignedIn();
  }

  Future<bool> signInWithEmail(String email, String password) =>
      _run(() => _identity.signInWithEmail(email, password));

  /// Creates the Firebase account, saves the profile in Firestore, then the
  /// AgriSense server creates the matching farmer account.
  Future<bool> signUp({
    required String fullName,
    required String email,
    required String password,
  }) =>
      _run(
        () => _identity.signUpWithEmail(fullName: fullName, email: email, password: password),
        fullName: fullName.trim(),
      );

  Future<bool> signInWithGoogle() => _run(_identity.signInWithGoogle);

  /// Sends Firebase's password reset email. Returns false on failure, with [failure] set.
  Future<bool> sendPasswordReset(String email) async {
    _busy = true;
    _failure = null;
    notifyListeners();
    try {
      await _identity.sendPasswordReset(email);
      return true;
    } on IdentityException catch (error) {
      // Firebase does not reveal whether an address has an account.
      if (error.error == IdentityError.invalidCredentials) return true;
      _failure = AuthFailure(_reasonFor(error.error));
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    if (_user != null) await hooks?.onSigningOut();
    await _endSession();
    await _identity.signOut();
    _user = null;
    _failure = null;
    notifyListeners();
  }

  Future<bool> _run(Future<Identity> Function() signIn, {String? fullName}) async {
    _busy = true;
    _failure = null;
    notifyListeners();
    bool ok = false;
    try {
      final Identity identity = await signIn();
      ok = await _exchange(identity, fullName: fullName);
    } on IdentityException catch (error) {
      // Closing Google's account picker is not an error worth showing.
      if (error.error != IdentityError.canceled) _failure = AuthFailure(_reasonFor(error.error));
    } catch (error) {
      debugPrint('Sign-in failed: $error');
      _failure = const AuthFailure(AuthFailureReason.unknown);
    } finally {
      _busy = false;
      notifyListeners();
    }
    if (ok) await hooks?.onSignedIn();
    return ok;
  }

  /// Trades a Firebase identity for AgriSense tokens. Sets [_failure] on refusal.
  Future<bool> _exchange(Identity identity, {String? fullName}) async {
    try {
      final Map<String, dynamic> data = await _api.post(
        '/api/auth/token/firebase/',
        <String, dynamic>{
          'id_token': identity.idToken,
          if (fullName != null && fullName.isNotEmpty) 'full_name': fullName,
        },
        authenticated: false,
      ) as Map<String, dynamic>;
      await _api.saveTokens(
        AuthTokens(access: data['access'] as String, refresh: data['refresh'] as String),
      );
      final AppUser user = AppUser.fromJson(data['user'] as Map<String, dynamic>);
      if (!user.isFarmer) {
        await _endSession();
        await _identity.signOut();
        _failure = const AuthFailure(AuthFailureReason.farmersOnly);
        return false;
      }
      _user = user;
      _provider = identity.provider;
      await _identity.linkProfile(identity, agrisenseUserId: user.id);
      return true;
    } on ApiException catch (error) {
      // The server refused this identity: do not keep a half-signed-in Firebase session.
      if (!error.isNetworkError) await _identity.signOut();
      _failure = AuthFailure(AuthFailureReason.api, error);
      return false;
    }
  }

  /// Revokes the refresh token on the server and forgets the local tokens.
  Future<void> _endSession() async {
    final String? refresh = await _api.refreshToken();
    if (refresh != null) {
      try {
        await _api.post('/api/auth/token/logout/', <String, dynamic>{'refresh': refresh},
            authenticated: false);
      } on ApiException {
        // Offline or already revoked: the local tokens are dropped either way.
      }
    }
    await _api.clearTokens();
  }

  void _onSessionExpired() {
    if (_user == null) return;
    _user = null;
    _failure = const AuthFailure(AuthFailureReason.sessionExpired);
    _identity.signOut();
    notifyListeners();
  }

  static AuthFailureReason _reasonFor(IdentityError error) => switch (error) {
        IdentityError.invalidCredentials => AuthFailureReason.invalidCredentials,
        IdentityError.emailInUse => AuthFailureReason.emailInUse,
        IdentityError.weakPassword => AuthFailureReason.weakPassword,
        IdentityError.invalidEmail => AuthFailureReason.invalidEmail,
        IdentityError.userDisabled => AuthFailureReason.userDisabled,
        IdentityError.tooManyRequests => AuthFailureReason.tooManyRequests,
        IdentityError.network => AuthFailureReason.network,
        IdentityError.google || IdentityError.canceled => AuthFailureReason.google,
        IdentityError.notConfigured => AuthFailureReason.notConfigured,
        IdentityError.unknown => AuthFailureReason.unknown,
      };
}
