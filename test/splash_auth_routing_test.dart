import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reminder/Screens/home.dart';
import 'package:reminder/Screens/login.dart';
import 'package:reminder/Screens/splash.dart';
import 'package:reminder/services/pref_service.dart';
import 'package:reminder/utils/shared_pref_util.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefUtil.init();
  });

  tearDown(() async {
    await PrefService.logout();
  });

  group('Phase 1: Splash Authentication Routing Tests', () {
    testWidgets('1. First launch without session navigates to LoginScreen',
        (WidgetTester tester) async {
      // SharedPreferences is empty (simulating clean first launch)
      expect(await PrefService.isLoggedIn(), isFalse);
      expect(await PrefService.getUserId(), isNull);

      await tester.pumpWidget(
        const MaterialApp(
          home: SplashScreen(delay: Duration.zero),
        ),
      );

      // Allow timer & async session check to complete
      await tester.pumpAndSettle();

      // Must navigate to LoginScreen, NOT HomeScreen
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
    });

    testWidgets('2. Logged-in launch with valid session navigates to HomeScreen',
        (WidgetTester tester) async {
      // Simulate active authenticated session
      await PrefService.saveUserSession(
        email: 'doctor@hospital.org',
        userId: 'USER-MED-777',
        name: 'Dr. Sarah Connor',
      );

      expect(await PrefService.isLoggedIn(), isTrue);
      expect(await PrefService.getUserId(), equals('USER-MED-777'));

      await tester.pumpWidget(
        MaterialApp(
          home: SplashScreen(
            delay: Duration.zero,
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Must navigate to HomeScreen, NOT LoginScreen
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
    });

    testWidgets('3. Logged-out launch navigates to LoginScreen',
        (WidgetTester tester) async {
      // Start with session, then log out
      await PrefService.saveUserSession(
        email: 'sarah@example.com',
        userId: 'USER-123',
        name: 'Sarah',
      );
      expect(await PrefService.isLoggedIn(), isTrue);

      // Perform logout
      await PrefService.logout();
      expect(await PrefService.isLoggedIn(), isFalse);
      expect(await PrefService.getUserId(), isNull);

      await tester.pumpWidget(
        const MaterialApp(
          home: SplashScreen(delay: Duration.zero),
        ),
      );

      await tester.pumpAndSettle();

      // Must navigate to LoginScreen
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
    });

    testWidgets(
        '4. Incomplete or corrupted session (isLoggedIn=true but missing userId) routes safely to LoginScreen',
        (WidgetTester tester) async {
      // Set isLoggedIn to true without setting userId or email
      await SharedPrefUtil.setBool('isLoggedIn', true);

      expect(await PrefService.isLoggedIn(), isTrue);
      expect(await PrefService.getUserId(), isNull);

      await tester.pumpWidget(
        const MaterialApp(
          home: SplashScreen(delay: Duration.zero),
        ),
      );

      await tester.pumpAndSettle();

      // Invalid/partial session must NOT allow access to Home
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
    });

    test('5. Logout clears all authentication and user identifying keys',
        () async {
      await PrefService.saveUserSession(
        email: 'alex@example.com',
        userId: 'USER-999',
        name: 'Alex Morgan',
      );

      expect(await PrefService.isLoggedIn(), isTrue);
      expect(await PrefService.getUserEmail(), equals('alex@example.com'));
      expect(await PrefService.getUserName(), equals('Alex Morgan'));
      expect(await PrefService.getUserId(), equals('USER-999'));

      // Perform logout
      await PrefService.logout();

      expect(await PrefService.isLoggedIn(), isFalse);
      final email = await PrefService.getUserEmail();
      final name = await PrefService.getUserName();
      expect(email == null || email.isEmpty, isTrue);
      expect(name == null || name.isEmpty, isTrue);
      expect(await PrefService.getUserId(), isNull);
    });

    testWidgets(
        '6. Preference reading type mismatch or exception does not leave splash screen stuck',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({'isLoggedIn': 'corrupt_string_value'});
      await SharedPrefUtil.init();

      await tester.pumpWidget(
        const MaterialApp(
          home: SplashScreen(delay: Duration.zero),
        ),
      );

      await tester.pumpAndSettle();

      // Must navigate safely to LoginScreen without being stuck on SplashScreen
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(SplashScreen), findsNothing);
    });

    testWidgets(
        '7. Splash screen layout renders without overflow across various screen sizes',
        (WidgetTester tester) async {
      final screenSizes = [
        const Size(320, 480), // small phone
        const Size(360, 640), // standard compact phone
        const Size(412, 915), // modern large phone
      ];

      for (final size in screenSizes) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: const TextScaler.linear(1.5),
              ),
              child: const SplashScreen(delay: Duration(seconds: 10)),
            ),
          ),
        );

        // Verify splash widgets are present without any exception or overflow
        expect(find.text('Smart Reminder'), findsOneWidget);
        expect(find.text('Never miss what matters'), findsOneWidget);
        expect(find.byIcon(Icons.notifications_rounded), findsOneWidget);
        expect(find.byIcon(Icons.check_rounded), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
      }
      tester.view.resetPhysicalSize();
    });
  });
}
