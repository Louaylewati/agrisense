import 'package:agrisense/services/identity_service.dart';

Identity identity({
  String uid = 'uid-1',
  String email = 'grower@example.com',
  String name = 'Field Grower',
  String provider = 'password',
}) =>
    Identity(uid: uid, idToken: 'firebase-id-token', email: email, displayName: name, provider: provider);

/// Stands in for Firebase Authentication and the Firestore profile.
class FakeIdentityService implements IdentityService {
  FakeIdentityService({this.available = true, this.signedIn});

  @override
  bool available;

  /// The persisted Firebase session, if any.
  Identity? signedIn;

  /// Thrown by the next sign-in, sign-up or reset, then cleared.
  IdentityException? failNext;

  final List<String> calls = <String>[];
  final Map<String, int> linkedProfiles = <String, int>{};

  @override
  Future<Identity?> current() async => signedIn;

  Future<Identity> _signIn(String call, Identity result) async {
    calls.add(call);
    if (!available) throw const IdentityException(IdentityError.notConfigured);
    final IdentityException? failure = failNext;
    failNext = null;
    if (failure != null) throw failure;
    return signedIn = result;
  }

  @override
  Future<Identity> signInWithEmail(String email, String password) =>
      _signIn('email:$email', identity(email: email));

  @override
  Future<Identity> signUpWithEmail({
    required String fullName,
    required String email,
    required String password,
  }) =>
      _signIn('signup:$fullName:$email', identity(email: email, name: fullName));

  @override
  Future<Identity> signInWithGoogle() => _signIn('google', identity(provider: 'google.com'));

  @override
  Future<void> sendPasswordReset(String email) async {
    calls.add('reset:$email');
    final IdentityException? failure = failNext;
    failNext = null;
    if (failure != null) throw failure;
  }

  @override
  Future<void> linkProfile(Identity identity, {required int agrisenseUserId}) async {
    linkedProfiles[identity.uid] = agrisenseUserId;
  }

  @override
  Future<void> signOut() async {
    calls.add('signOut');
    signedIn = null;
  }
}
