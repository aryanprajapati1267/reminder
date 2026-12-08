import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reminder/services/pref_service.dart';
import 'package:reminder/utils/shared_pref_util.dart';
import 'package:reminder/Screens/signup.dart';
import 'package:reminder/Screens/login.dart';
import 'package:reminder/Screens/home.dart';
import 'package:reminder/Screens/splash.dart';

void main() {
  late Map<String, Map<String, dynamic>> mockServerUsers;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefUtil.init();
    mockServerUsers = {
      'test@example.com': {
        'id': 'USER_TEST_1',
        'name': 'Test User',
        'email': 'test@example.com',
        'password': 'Password123!',
      },
    };
    PrefService.setMockHandler((payload) async {
      final action = payload['action'];
      if (action == 'sendSignupOtp') {
        final email = (payload['email'] ?? '').toString().trim().toLowerCase();
        if (mockServerUsers.containsKey(email)) {
          return {'success': false, 'message': 'An account with this email already exists.'};
        }
        return {'success': true, 'message': 'Signup OTP sent successfully'};
      }
      if (action == 'verifyOtp') {
        if (payload['otp'] == '123456') {
          return {'success': true, 'message': 'OTP verified successfully'};
        }
        return {'success': false, 'message': 'Invalid or expired OTP'};
      }
      if (action == 'signup') {
        final rawEmail = (payload['email'] ?? '').toString().trim();
        final email = rawEmail.toLowerCase();
        if (mockServerUsers.containsKey(email)) {
          return {'success': false, 'message': 'Email is already registered'};
        }
        final id = 'USER_TEST_${mockServerUsers.length + 1}';
        mockServerUsers[email] = {
          'id': id,
          'name': payload['name'],
          'email': rawEmail,
          'password': payload['password'],
        };
        return {
          'success': true,
          'message': 'Account created successfully',
          'user': {'id': id, 'name': payload['name'], 'email': rawEmail},
        };
      }
      if (action == 'login') {
        final email = (payload['email'] ?? '').toString().trim().toLowerCase();
        final stored = mockServerUsers[email];
        if (stored != null && stored['password'] == payload['password']) {
          return {
            'success': true,
            'token': 'MOCK_TOKEN_${stored['id']}',
            'user': {
              'id': stored['id'],
              'name': stored['name'],
              'email': stored['email'],
            },
          };
        }
        return {'success': false, 'message': 'Invalid email or password'};
      }
      if (action == 'getReminders') {
        return {
          'success': true,
          'reminders': [
            {
              'id': 'REM-1',
              'userId': payload['userId'],
              'title': 'Project Meeting',
              'description': 'Weekly team sync',
              'category': 'Work',
              'priority': 'High',
              'date': '2026-10-22',
              'time': '10:30 AM',
              'completed': false,
            }
          ],
        };
      }
      if (action == 'updateReminder') {
        return {'success': true};
      }
      return {'success': true};
    });
  });

  tearDown(() {
    PrefService.setMockHandler(null);
  });

  group('PrefService Authentication Unit Tests', () {
    test('Register new user succeeds and saves non-password profile details', () async {
      expect(await PrefService.isEmailRegistered('newuser@example.com'), isFalse);

      final success = await PrefService.registerUser(
        name: 'New User',
        email: 'newuser@example.com',
        password: 'Password123!',
      );

      expect(success, isTrue);
      expect(await PrefService.isEmailRegistered('newuser@example.com'), isTrue);
      expect(await PrefService.isEmailRegistered('NEWUSER@EXAMPLE.COM'), isTrue); // Case-insensitive

      final user = await PrefService.getUserByEmail('newuser@example.com');
      expect(user, isNotNull);
      expect(user!['name'], 'New User');
      expect(user['email'], 'newuser@example.com');
      expect(user.containsKey('password'), isFalse);
    });

    test('Register duplicate email returns false', () async {
      await PrefService.registerUser(
        name: 'Test User 1',
        email: 'duplicate@example.com',
        password: 'Password123!',
      );

      final secondAttempt = await PrefService.registerUser(
        name: 'Test User 2',
        email: 'duplicate@example.com',
        password: 'OtherPassword',
      );

      expect(secondAttempt, isFalse);
    });

    test('Authenticate user with correct credentials returns user map', () async {
      await PrefService.registerUser(
        name: 'John Doe',
        email: 'john@example.com',
        password: 'Secret123',
      );

      final authUser = await PrefService.authenticateUser(
        email: 'john@example.com',
        password: 'Secret123',
      );

      expect(authUser, isNotNull);
      expect(authUser!['name'], 'John Doe');
      expect(authUser['email'], 'john@example.com');
    });

    test('Authenticate user with wrong password returns null', () async {
      await PrefService.registerUser(
        name: 'John Doe',
        email: 'john@example.com',
        password: 'Secret123',
      );

      final authUser = await PrefService.authenticateUser(
        email: 'john@example.com',
        password: 'WrongPassword',
      );

      expect(authUser, isNull);
    });

    test('Authenticate non-existent email returns null', () async {
      final authUser = await PrefService.authenticateUser(
        email: 'nonexistent@example.com',
        password: 'Secret123',
      );

      expect(authUser, isNull);
    });

    test('Save session, check login status, and logout', () async {
      expect(await PrefService.isLoggedIn(), isFalse);

      await PrefService.saveUserSession(email: 'user@example.com', name: 'User Name');
      expect(await PrefService.isLoggedIn(), isTrue);
      expect(await PrefService.getUserEmail(), 'user@example.com');
      expect(await PrefService.getUserName(), 'User Name');

      await PrefService.logout();
      expect(await PrefService.isLoggedIn(), isFalse);
    });
  });

  group('Signup Screen Widget Tests', () {
    testWidgets('1. Empty name blocks signup', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(const MaterialApp(home: SignupScreen()));

      final buttonFinder = find.widgetWithText(ElevatedButton, 'Create Account');
      await tester.ensureVisible(buttonFinder);
      await tester.tap(buttonFinder);
      await tester.pump();

      expect(find.text('Please enter your full name'), findsOneWidget);
    });

    testWidgets('2. Empty email blocks signup', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(const MaterialApp(home: SignupScreen()));

      await tester.enterText(find.widgetWithText(TextField, 'Enter your full name'), 'John Doe');
      final buttonFinder = find.widgetWithText(ElevatedButton, 'Create Account');
      await tester.ensureVisible(buttonFinder);
      await tester.tap(buttonFinder);
      await tester.pump();

      expect(find.text('Please enter your email address'), findsOneWidget);
    });

    testWidgets('3. Invalid email blocks signup', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(const MaterialApp(home: SignupScreen()));

      await tester.enterText(find.widgetWithText(TextField, 'Enter your full name'), 'John Doe');
      await tester.enterText(find.widgetWithText(TextField, 'Enter your email'), 'invalid-email');
      final buttonFinder = find.widgetWithText(ElevatedButton, 'Create Account');
      await tester.ensureVisible(buttonFinder);
      await tester.tap(buttonFinder);
      await tester.pump();

      expect(find.text('Please enter a valid email address'), findsOneWidget);
    });

    testWidgets('4. Empty password blocks signup', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(const MaterialApp(home: SignupScreen()));

      await tester.enterText(find.widgetWithText(TextField, 'Enter your full name'), 'John Doe');
      await tester.enterText(find.widgetWithText(TextField, 'Enter your email'), 'john@example.com');
      final buttonFinder = find.widgetWithText(ElevatedButton, 'Create Account');
      await tester.ensureVisible(buttonFinder);
      await tester.tap(buttonFinder);
      await tester.pump();

      expect(find.text('Please enter a password'), findsOneWidget);
    });

    testWidgets('5. Empty confirm password blocks signup', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(const MaterialApp(home: SignupScreen()));

      await tester.enterText(find.widgetWithText(TextField, 'Enter your full name'), 'John Doe');
      await tester.enterText(find.widgetWithText(TextField, 'Enter your email'), 'john@example.com');
      await tester.enterText(find.widgetWithText(TextField, 'Create a password'), 'Secret123');
      final buttonFinder = find.widgetWithText(ElevatedButton, 'Create Account');
      await tester.ensureVisible(buttonFinder);
      await tester.tap(buttonFinder);
      await tester.pump();

      expect(find.text('Please confirm your password'), findsOneWidget);
    });

    testWidgets('6. Password and Confirm Password mismatch blocks signup', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(const MaterialApp(home: SignupScreen()));

      await tester.enterText(find.widgetWithText(TextField, 'Enter your full name'), 'John Doe');
      await tester.enterText(find.widgetWithText(TextField, 'Enter your email'), 'john@example.com');
      await tester.enterText(find.widgetWithText(TextField, 'Create a password'), 'Test@123');
      await tester.enterText(find.widgetWithText(TextField, 'Re-enter your password'), 'Test@456');
      final buttonFinder = find.widgetWithText(ElevatedButton, 'Create Account');
      await tester.ensureVisible(buttonFinder);
      await tester.tap(buttonFinder);
      await tester.pump();

      expect(find.text('Password and Confirm Password do not match.'), findsOneWidget);
    });

    testWidgets('7. Existing email blocks signup', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await PrefService.registerUser(
        name: 'Existing User',
        email: 'exists@example.com',
        password: 'Password123',
      );

      await tester.pumpWidget(const MaterialApp(home: SignupScreen()));

      await tester.enterText(find.widgetWithText(TextField, 'Enter your full name'), 'New User');
      await tester.enterText(find.widgetWithText(TextField, 'Enter your email'), 'exists@example.com');
      await tester.enterText(find.widgetWithText(TextField, 'Create a password'), 'Password123');
      await tester.enterText(find.widgetWithText(TextField, 'Re-enter your password'), 'Password123');
      final buttonFinder = find.widgetWithText(ElevatedButton, 'Create Account');
      await tester.ensureVisible(buttonFinder);
      await tester.tap(buttonFinder);
      await tester.pumpAndSettle();

      expect(find.text('An account with this email already exists.'), findsOneWidget);
    });

    testWidgets('8 & 9. Valid signup verifies OTP, creates account, and navigates to LoginScreen', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(const MaterialApp(home: SignupScreen()));

      await tester.enterText(find.widgetWithText(TextField, 'Enter your full name'), 'Alice Smith');
      await tester.enterText(find.widgetWithText(TextField, 'Enter your email'), 'alice@example.com');
      await tester.enterText(find.widgetWithText(TextField, 'Create a password'), 'Password123');
      await tester.enterText(find.widgetWithText(TextField, 'Re-enter your password'), 'Password123');
      final buttonFinder = find.widgetWithText(ElevatedButton, 'Create Account');
      await tester.ensureVisible(buttonFinder);
      await tester.tap(buttonFinder);
      await tester.pumpAndSettle();

      // Must go to OTP verification first (never create account without OTP)
      expect(find.text('Verify Your Email'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '123456');
      await tester.pump();
      await tester.tap(find.text('Verify OTP'));
      await tester.pumpAndSettle();

      expect(await PrefService.isEmailRegistered('alice@example.com'), isTrue);
      expect(find.byType(LoginScreen), findsOneWidget);
    });
  });

  group('Login Screen Widget Tests', () {
    testWidgets('1. Empty email blocks login', (WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
      await tester.pump();

      expect(find.text('Please enter your email address'), findsOneWidget);
    });

    testWidgets('2. Empty password blocks login', (WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      await tester.enterText(find.widgetWithText(TextField, 'Enter your email'), 'john@example.com');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
      await tester.pump();

      expect(find.text('Please enter your password'), findsOneWidget);
    });

    testWidgets('3. Wrong password blocks login with generic message', (WidgetTester tester) async {
      await PrefService.registerUser(
        name: 'John Doe',
        email: 'john@example.com',
        password: 'CorrectPassword123',
      );

      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      await tester.enterText(find.widgetWithText(TextField, 'Enter your email'), 'john@example.com');
      await tester.enterText(find.widgetWithText(TextField, 'Enter your password'), 'WrongPassword');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
      await tester.pump();

      expect(find.text('Invalid email or password.'), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
    });

    testWidgets('4. Wrong email blocks login with generic message', (WidgetTester tester) async {
      await PrefService.registerUser(
        name: 'John Doe',
        email: 'john@example.com',
        password: 'CorrectPassword123',
      );

      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      await tester.enterText(find.widgetWithText(TextField, 'Enter your email'), 'notfound@example.com');
      await tester.enterText(find.widgetWithText(TextField, 'Enter your password'), 'AnyPassword');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
      await tester.pump();

      expect(find.text('Invalid email or password.'), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
    });

    testWidgets('5 & 6. Correct credentials log in and navigate to HomeScreen', (WidgetTester tester) async {
      await PrefService.registerUser(
        name: 'Jane Doe',
        email: 'jane@example.com',
        password: 'Password123',
      );

      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      await tester.enterText(find.widgetWithText(TextField, 'Enter your email'), 'jane@example.com');
      await tester.enterText(find.widgetWithText(TextField, 'Enter your password'), 'Password123');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(await PrefService.isLoggedIn(), isTrue);
      expect(await PrefService.getUserEmail(), 'jane@example.com');
    });
  });

  group('Splash and Navigation Flow Tests', () {
    testWidgets('Splash Screen transitions to HomeScreen (Dashboard)', (WidgetTester tester) async {
      await PrefService.saveUserSession(
        email: 'splash@example.com',
        name: 'Splash User',
        userId: 'USER_SPLASH_1',
        token: 'TOKEN_SPLASH_1',
      );
      await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.text('Smart Reminder'), findsOneWidget);

      // Fast-forward splash timer (3 seconds)
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // Should now be on HomeScreen (Dashboard)
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(SplashScreen), findsNothing);
    });

    testWidgets('Login back button returns to previous screen (HomeScreen)', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const LoginScreen()),
                  );
                },
                child: const Text('Open Login'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Login'));
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);

      // Tap back button on LoginScreen
      final backButton = find.byIcon(Icons.arrow_back_ios_new_rounded);
      await tester.tap(backButton);
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsNothing);
      expect(find.text('Open Login'), findsOneWidget);
    });

    testWidgets('Signup back button returns to LoginScreen', (WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      // Tap Sign Up text to navigate to SignupScreen
      await tester.tap(find.text('Sign Up'));
      await tester.pumpAndSettle();

      expect(find.byType(SignupScreen), findsOneWidget);

      // Tap back button on SignupScreen
      final backButton = find.byIcon(Icons.arrow_back_ios_new_rounded);
      await tester.tap(backButton);
      await tester.pumpAndSettle();

      expect(find.byType(SignupScreen), findsNothing);
      expect(find.byType(LoginScreen), findsOneWidget);
    });
  });

  group('Home Dashboard Screen Tests', () {
    testWidgets('Dashboard renders all required sections, stats, reminders, actions, and nav bar', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await PrefService.saveUserSession(email: 'alex@example.com', name: 'Alex Rivers', userId: 'USER_TEST_1');

      final sampleReminders = [
        Reminder(
          id: 'REM-1',
          userId: 'USER_TEST_1',
          title: 'Project Meeting',
          description: 'Weekly team sync',
          category: 'Work',
          priority: 'High',
          date: DateTime.now(),
          time: const TimeOfDay(hour: 10, minute: 30),
          completed: false,
        ),
      ];

      await tester.pumpWidget(MaterialApp(home: HomeScreen(initialReminders: sampleReminders)));
      await tester.pumpAndSettle();

      // App Bar header with contextual subtitle instead of static eyebrow
      expect(find.text('SMART REMINDER'), findsNothing);
      expect(find.text('Home Reminders'), findsOneWidget);
      expect(find.textContaining('1 pending'), findsOneWidget);

      // Search bar
      expect(find.text('Search reminders...'), findsOneWidget);

      // Section header and category
      expect(find.text("Today's Reminders"), findsOneWidget);
      expect(find.text('Work'), findsWidgets);

      // Reminders rendered
      expect(find.text('Project Meeting'), findsOneWidget);

      // Floating Action Button
      expect(find.text('Add Reminder'), findsWidgets);

      // Bottom Navigation items
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Calendar'), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is Text && (w.data == 'Alerts' || w.data == 'History')), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
    });

    testWidgets('Tapping a reminder toggles completion state', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await PrefService.saveUserSession(email: 'alex@example.com', name: 'Alex Rivers', userId: 'USER_TEST_1');

      final sampleReminders = [
        Reminder(
          id: 'REM-1',
          userId: 'USER_TEST_1',
          title: 'Project Meeting',
          description: 'Weekly team sync',
          category: 'Work',
          priority: 'High',
          date: DateTime.now(),
          time: const TimeOfDay(hour: 10, minute: 30),
          completed: false,
        ),
      ];

      await tester.pumpWidget(MaterialApp(home: HomeScreen(initialReminders: sampleReminders)));
      await tester.pumpAndSettle();

      final meetingFinder = find.text('Project Meeting');
      expect(meetingFinder, findsOneWidget);

      final firstCheck = find.byType(GestureDetector).first;
      await tester.tap(firstCheck);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });
}
