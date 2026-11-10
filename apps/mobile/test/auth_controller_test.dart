import 'package:agrisense/services/auth_controller.dart';
import 'package:agrisense/services/local_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AuthController> _controller() async {
  final LocalStore store = LocalStore();
  await store.init();
  return AuthController(store);
}

Future<bool> _signup(
  AuthController auth, {
  String email = 'farmer@example.com',
  String password = 'secret123',
}) {
  return auth.signup(
    fullName: 'Amina El Idrissi',
    email: email,
    phone: '+212 600 000 000',
    region: 'Souss-Massa',
    password: password,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('signup creates an account and starts a session', () async {
    final AuthController auth = await _controller();

    final bool ok = await _signup(auth);

    expect(ok, isTrue);
    expect(auth.isAuthenticated, isTrue);
    expect(auth.user?.email, 'farmer@example.com');
    expect(auth.user?.role, 'farmer');
    expect(auth.error, isNull);
  });

  test('signup rejects a duplicate email (case-insensitive)', () async {
    final AuthController auth = await _controller();
    await _signup(auth, email: 'Farmer@Example.com');
    await auth.logout();

    final bool ok = await _signup(auth, email: 'farmer@example.com');

    expect(ok, isFalse);
    expect(auth.user, isNull);
    expect(auth.error, 'An account with this email already exists.');
  });

  test('login fails for unknown email and wrong password', () async {
    final AuthController auth = await _controller();
    await _signup(auth);
    await auth.logout();

    expect(await auth.login('missing@example.com', 'secret123'), isFalse);
    expect(auth.error, 'No account found for that email.');

    expect(await auth.login('farmer@example.com', 'wrong'), isFalse);
    expect(auth.error, 'Incorrect password. Please try again.');

    expect(await auth.login('farmer@example.com', 'secret123'), isTrue);
    expect(auth.isAuthenticated, isTrue);
    expect(auth.error, isNull);
  });

  test('demo login creates a reusable demo account', () async {
    final AuthController auth = await _controller();

    expect(await auth.loginDemo(), isTrue);
    expect(auth.user?.email, 'demo@agrisense.app');

    await auth.logout();
    expect(await auth.loginDemo(), isTrue);
    expect(auth.user?.fullName, 'Demo Farmer');
  });

  test('profile updates are persisted and restored', () async {
    final AuthController auth = await _controller();
    await _signup(auth);

    final bool updated = await auth.updateProfile(
      fullName: 'Amina B.',
      phone: '+212 611 111 111',
      region: 'Rabat-Salé-Kénitra',
    );

    expect(updated, isTrue);
    expect(auth.user?.fullName, 'Amina B.');
    expect(auth.user?.region, 'Rabat-Salé-Kénitra');

    final AuthController restored = await _controller();
    await restored.restoreSession();

    expect(restored.isAuthenticated, isTrue);
    expect(restored.user?.fullName, 'Amina B.');
    expect(restored.user?.region, 'Rabat-Salé-Kénitra');
    expect(restored.loading, isFalse);
  });

  test('logout clears the session but keeps the account', () async {
    final AuthController auth = await _controller();
    await _signup(auth);

    await auth.logout();
    expect(auth.isAuthenticated, isFalse);

    final AuthController restored = await _controller();
    await restored.restoreSession();
    expect(restored.isAuthenticated, isFalse);

    expect(await restored.login('farmer@example.com', 'secret123'), isTrue);
  });

  test('updateProfile is a no-op when nobody is signed in', () async {
    final AuthController auth = await _controller();

    final bool updated = await auth.updateProfile(
      fullName: 'Nobody',
      phone: '',
      region: '',
    );

    expect(updated, isFalse);
    expect(auth.user, isNull);
  });
}
