import 'package:agrisense/app.dart';
import 'package:agrisense/core/validators.dart';
import 'package:agrisense/services/auth_controller.dart';
import 'package:agrisense/services/local_store.dart';
import 'package:agrisense/services/review_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('validators', () {
    test('accepts a well-formed email', () {
      expect(validateEmail('farmer@example.com'), isNull);
    });

    test('rejects a malformed email', () {
      expect(validateEmail('farmer@'), isNotNull);
      expect(validateEmail(''), isNotNull);
    });

    test('requires a password of at least six characters', () {
      expect(validatePassword('123'), isNotNull);
      expect(validatePassword('123456'), isNull);
    });
  });

  testWidgets('shows the sign-in screen when no session exists',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final LocalStore store = LocalStore();
    await store.init();
    final AuthController auth = AuthController(store);
    final ReviewController reviews = ReviewController(store, auth);

    await tester.pumpWidget(AgriSenseApp(auth: auth, reviews: reviews));
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Try the demo account'), findsOneWidget);
  });

  testWidgets('demo sign-in opens the dashboard', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final LocalStore store = LocalStore();
    await store.init();
    final AuthController auth = AuthController(store);
    final ReviewController reviews = ReviewController(store, auth);

    await tester.pumpWidget(AgriSenseApp(auth: auth, reviews: reviews));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Try the demo account'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Hello,'), findsOneWidget);
    expect(find.text('Check a sick crop'), findsOneWidget);
  });
}
