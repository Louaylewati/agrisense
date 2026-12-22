import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../core/app_config.dart';
import '../core/firebase_setup.dart';

/// Why a Firebase sign-in failed.
enum IdentityError {
  invalidCredentials,
  emailInUse,
  weakPassword,
  invalidEmail,
  userDisabled,
  tooManyRequests,
  network,
  google,
  canceled,
  notConfigured,
  unknown,
}

class IdentityException implements Exception {
  const IdentityException(this.error, [this.details]);

  final IdentityError error;
  final String? details;

  @override
  String toString() => 'IdentityException($error, $details)';
}

/// A person Firebase has authenticated.
class Identity {
  const Identity({
    required this.uid,
    required this.idToken,
    required this.email,
    required this.displayName,
    required this.provider,
  });

  final String uid;

  /// Proof of the sign-in for the AgriSense server (valid for an hour).
  final String idToken;
  final String email;
  final String displayName;

  /// `password` or `google.com`.
  final String provider;
}

/// Who the person is: Firebase Authentication (email/password and Google),
/// plus their profile document in Cloud Firestore.
///
/// AgriSense's own server stays the source of truth for submissions and
/// chats; it trusts the Firebase ID token to know who is calling.
abstract class IdentityService {
  bool get available;

  /// A Firebase session survives app restarts; this resumes it, if any.
  Future<Identity?> current();

  Future<Identity> signInWithEmail(String email, String password);

  Future<Identity> signUpWithEmail({
    required String fullName,
    required String email,
    required String password,
  });

  Future<Identity> signInWithGoogle();

  Future<void> sendPasswordReset(String email);

  /// Records the AgriSense account the identity is linked to.
  Future<void> linkProfile(Identity identity, {required int agrisenseUserId});

  Future<void> signOut();
}

class FirebaseIdentityService implements IdentityService {
  FirebaseIdentityService();

  static const Duration _profileTimeout = Duration(seconds: 8);

  bool _googleReady = false;

  @override
  bool get available => FirebaseSetup.ready;

  FirebaseAuth get _auth => FirebaseAuth.instance;

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  @override
  Future<Identity?> current() async {
    if (!available) return null;
    final User? user = _auth.currentUser;
    if (user == null) return null;
    try {
      return await _identityOf(user);
    } on IdentityException {
      return null;
    }
  }

  @override
  Future<Identity> signInWithEmail(String email, String password) {
    return _guard(() async {
      final UserCredential credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final Identity identity = await _identityOf(credential.user!);
      await _saveProfile(identity, isNew: false);
      return identity;
    });
  }

  @override
  Future<Identity> signUpWithEmail({
    required String fullName,
    required String email,
    required String password,
  }) {
    return _guard(() async {
      final UserCredential credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim().toLowerCase(),
        password: password,
      );
      final User user = credential.user!;
      await user.updateDisplayName(fullName.trim());
      final Identity identity = await _identityOf(user, displayName: fullName.trim());
      // The sign-up form is saved in Firestore first; the AgriSense server is synced next.
      await _saveProfile(identity, isNew: true);
      return identity;
    });
  }

  @override
  Future<Identity> signInWithGoogle() {
    return _guard(() async {
      final GoogleSignIn google = GoogleSignIn.instance;
      if (!_googleReady) {
        await google.initialize(
          serverClientId:
              AppConfig.googleServerClientId.isEmpty ? null : AppConfig.googleServerClientId,
        );
        _googleReady = true;
      }
      final GoogleSignInAccount account = await google.authenticate();
      final String? googleToken = account.authentication.idToken;
      if (googleToken == null) throw const IdentityException(IdentityError.google, 'no ID token');

      final UserCredential credential =
          await _auth.signInWithCredential(GoogleAuthProvider.credential(idToken: googleToken));
      final Identity identity = await _identityOf(credential.user!);
      await _saveProfile(identity, isNew: credential.additionalUserInfo?.isNewUser ?? false);
      return identity;
    });
  }

  @override
  Future<void> sendPasswordReset(String email) {
    return _guard(() => _auth.sendPasswordResetEmail(email: email.trim()));
  }

  @override
  Future<void> linkProfile(Identity identity, {required int agrisenseUserId}) async {
    if (!available) return;
    try {
      await _users.doc(identity.uid).set(<String, dynamic>{
        'agrisenseUserId': agrisenseUserId,
        'syncedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)).timeout(_profileTimeout);
    } catch (error) {
      debugPrint('Could not update the Firestore profile: $error');
    }
  }

  @override
  Future<void> signOut() async {
    if (!available) return;
    try {
      if (_googleReady) await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Not signed in with Google.
    }
    await _auth.signOut();
  }

  Future<Identity> _identityOf(User user, {String? displayName}) async {
    final String? token = await user.getIdToken();
    if (token == null) throw const IdentityException(IdentityError.unknown, 'no ID token');
    final String provider = user.providerData.isEmpty
        ? 'password'
        : user.providerData.first.providerId;
    return Identity(
      uid: user.uid,
      idToken: token,
      email: user.email ?? '',
      displayName: displayName ?? user.displayName ?? '',
      provider: provider,
    );
  }

  /// The farmer's profile in Cloud Firestore (`users/{uid}`), readable and
  /// writable only by that farmer (see `firestore.rules`).
  ///
  /// A failure here (offline, rules not deployed) does not block the sign-in:
  /// the AgriSense server has everything it needs from the ID token.
  Future<void> _saveProfile(Identity identity, {required bool isNew}) async {
    try {
      await _users.doc(identity.uid).set(<String, dynamic>{
        'uid': identity.uid,
        'email': identity.email,
        if (identity.displayName.isNotEmpty) 'fullName': identity.displayName,
        'provider': identity.provider,
        'role': 'farmer',
        'lastSignInAt': FieldValue.serverTimestamp(),
        if (isNew) 'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)).timeout(_profileTimeout);
    } catch (error) {
      debugPrint('Could not save the Firestore profile: $error');
    }
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    if (!available) throw const IdentityException(IdentityError.notConfigured);
    try {
      return await action();
    } on FirebaseAuthException catch (error) {
      throw IdentityException(_fromCode(error.code), error.message);
    } on GoogleSignInException catch (error) {
      throw IdentityException(
        error.code == GoogleSignInExceptionCode.canceled
            ? IdentityError.canceled
            : IdentityError.google,
        error.description,
      );
    }
  }

  static IdentityError _fromCode(String code) => switch (code) {
        'invalid-credential' ||
        'wrong-password' ||
        'user-not-found' ||
        'INVALID_LOGIN_CREDENTIALS' =>
          IdentityError.invalidCredentials,
        'email-already-in-use' || 'credential-already-in-use' => IdentityError.emailInUse,
        'account-exists-with-different-credential' => IdentityError.emailInUse,
        'weak-password' => IdentityError.weakPassword,
        'invalid-email' || 'missing-email' => IdentityError.invalidEmail,
        'user-disabled' => IdentityError.userDisabled,
        'too-many-requests' => IdentityError.tooManyRequests,
        'network-request-failed' => IdentityError.network,
        'operation-not-allowed' || 'configuration-not-found' => IdentityError.notConfigured,
        _ => IdentityError.unknown,
      };
}
