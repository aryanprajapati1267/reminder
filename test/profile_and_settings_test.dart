import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reminder/services/pref_service.dart';
import 'package:reminder/utils/shared_pref_util.dart';
import 'package:reminder/Screens/profile.dart';
import 'package:reminder/Screens/edit_profile.dart';
import 'package:reminder/Screens/settings.dart';
import 'package:reminder/Screens/change_password.dart';
import 'package:reminder/Screens/forgot_password.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefUtil.init();
    await PrefService.registerUser(
      name: 'Alex Morgan',
      email: 'alex.morgan@example.com',
      password: 'OldSecret1',
    );
    await PrefService.saveUserSession(
      email: 'alex.morgan@example.com',
      name: 'Alex Morgan',
      userId: 'test-user-123',
      token: 'mock-session-token',
    );
    PrefService.setMockHandler((payload) async {
      final action = payload['action'];
      if (action == 'changePassword') {
        return {'success': true, 'message': 'Password updated successfully'};
      }
      if (action == 'sendResetOtp') {
        return {'success': true, 'message': 'Password reset OTP sent successfully'};
      }
      if (action == 'verifyOtp') {
        if (payload['otp'] == '123456') {
          return {
            'success': true,
            'message': 'OTP verified successfully',
            'resetToken': 'mock-reset-token-123',
          };
        }
        return {'success': false, 'message': 'Invalid or expired OTP'};
      }
      if (action == 'resetPassword') {
        if (payload['resetToken'] == 'mock-reset-token-123') {
          return {'success': true, 'message': 'Password reset successfully'};
        }
        return {'success': false, 'message': 'Missing reset verification'};
      }
      return {'success': true};
    });
  });

  tearDown(() {
    PrefService.setMockHandler(null);
  });

  group('1. ProfileScreen Widget Tests', () {
    testWidgets('Renders Profile header, user card, and all 4 options', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(const MaterialApp(home: ProfileScreen()));
      await tester.pumpAndSettle();

      // Header
      expect(find.text('Profile'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsOneWidget);

      // User card
      expect(find.text('Alex Morgan'), findsOneWidget);
      expect(find.text('alex.morgan@example.com'), findsOneWidget);
      expect(find.text('Edit Profile'), findsOneWidget); // List option only (purple pill button removed)

      // Options list
      expect(find.text('Change Password'), findsOneWidget);
      expect(find.text('Notification Settings'), findsOneWidget);
      expect(find.text('Logout'), findsOneWidget);
    });

    testWidgets('Tapping Logout shows confirmation dialog', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(const MaterialApp(home: ProfileScreen()));
      await tester.pumpAndSettle();

      // Tap Logout tile
      await tester.tap(find.text('Logout'));
      await tester.pumpAndSettle();

      // Dialog is displayed
      expect(find.text('Are you sure you want to sign out from your account?'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);

      // Tap Cancel closes dialog
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Are you sure you want to sign out from your account?'), findsNothing);
    });
  });

  group('2. EditProfileScreen Widget Tests', () {
    testWidgets('Pre-fills current user data and validates inputs', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(const MaterialApp(home: EditProfileScreen()));
      await tester.pumpAndSettle();

      // Check header and pre-filled inputs
      expect(find.text('Edit Profile'), findsOneWidget);
      expect(find.text('Full Name'), findsOneWidget);
      expect(find.text('Email'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Alex Morgan'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'alex.morgan@example.com'), findsOneWidget);

      // Clear full name and try to save
      await tester.enterText(find.widgetWithText(TextField, 'Alex Morgan'), '');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(find.text('Please enter your full name'), findsOneWidget);

      // Verify email field is read-only
      final emailFinder = find.widgetWithText(TextField, 'alex.morgan@example.com');
      final emailWidget = tester.widget<TextField>(emailFinder);
      expect(emailWidget.readOnly, isTrue);

      // Valid update of full name
      await tester.enterText(find.widgetWithText(TextField, ''), 'John Doe');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      // User session should have updated name while keeping email unchanged
      expect(await PrefService.getUserName(), 'John Doe');
      expect(await PrefService.getUserEmail(), 'alex.morgan@example.com');
    });
  });

  group('3. SettingsScreen Widget Tests', () {
    testWidgets('Renders all 4 sections with switches and options', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('NOTIFICATIONS'), findsOneWidget);
      expect(find.text('APPEARANCE'), findsOneWidget);
      expect(find.text('REMINDERS'), findsOneWidget);
      expect(find.text('ACCOUNT'), findsOneWidget);

      expect(find.text('Notifications'), findsOneWidget);
      expect(find.text('Sound'), findsOneWidget);
      expect(find.text('Vibration'), findsOneWidget);
      expect(find.text('Dark Mode'), findsOneWidget);
      expect(find.text('Default Priority'), findsOneWidget);
      expect(find.text('Notification Preferences'), findsOneWidget);
      expect(find.text('Change Password'), findsOneWidget);
      expect(find.text('Logout'), findsOneWidget);
    });

    testWidgets('Toggling notifications switch updates preference', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
      await tester.pumpAndSettle();

      final switchFinder = find.byType(Switch).first;
      expect(switchFinder, findsOneWidget);

      await tester.tap(switchFinder);
      await tester.pumpAndSettle();

      expect(await PrefService.getNotificationsEnabled(), isFalse);
    });
  });

  group('4. ChangePasswordScreen Widget Tests', () {
    testWidgets('Validates password fields and requirements', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(const MaterialApp(home: ChangePasswordScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Change Password'), findsOneWidget);
      expect(find.text('Password Requirements'), findsOneWidget);
      expect(find.text('Current Password'), findsOneWidget);
      expect(find.text('New Password'), findsOneWidget);
      expect(find.text('Confirm New Password'), findsOneWidget);

      // Attempt submit empty
      await tester.tap(find.text('Update Password'));
      await tester.pumpAndSettle();

      expect(find.text('Current password cannot be empty'), findsOneWidget);
      expect(find.text('New password cannot be empty'), findsOneWidget);
      expect(find.text('Confirm password cannot be empty'), findsOneWidget);

      // Short password validation
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'OldSecret1');
      await tester.enterText(fields.at(1), '123');
      await tester.enterText(fields.at(2), '123');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Update Password'));
      await tester.pumpAndSettle();

      expect(find.text('New password must be at least 6 characters'), findsOneWidget);

      // Password mismatch
      await tester.enterText(fields.at(1), 'NewSecret123');
      await tester.enterText(fields.at(2), 'Different123');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Update Password'));
      await tester.pumpAndSettle();

      expect(find.text('New Password and Confirm New Password must match'), findsOneWidget);

      // Valid update
      await tester.enterText(fields.at(2), 'NewSecret123');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Update Password'));
      await tester.pumpAndSettle();

      expect(find.text('Password updated successfully'), findsOneWidget);
    });
  });

  group('5. ForgotPasswordScreen Widget Tests', () {
    testWidgets('Flow: Email -> OTP Verification Screen -> Change Password -> Success State', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(const MaterialApp(home: ForgotPasswordScreen()));
      await tester.pumpAndSettle();

      // Step 1: Email
      expect(find.text('Forgot Password?'), findsOneWidget);
      expect(find.text('Enter your registered email address to reset your password.'), findsOneWidget);
      expect(find.text('Send Reset Link / OTP'), findsOneWidget);

      // Enter empty email
      await tester.tap(find.text('Send Reset Link / OTP'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter your email address'), findsOneWidget);

      // Enter valid email
      await tester.enterText(find.byType(TextField).first, 'alex.morgan@example.com');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Send Reset Link / OTP'));
      await tester.pumpAndSettle();

      // Step 2: Dedicated OTP Verification page opens first
      expect(find.text('Verify Reset Code'), findsOneWidget);
      expect(find.text('alex.morgan@example.com'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '123456');
      await tester.pump();
      await tester.tap(find.text('Verify OTP'));
      await tester.pumpAndSettle();

      // Step 3: Change Password page opens after OTP verification (without OTP box)
      expect(find.text('Change Password'), findsOneWidget);
      expect(find.text('OTP Verified'), findsOneWidget);
      expect(find.text('Verification Code (OTP)'), findsNothing);
      expect(find.text('New Password'), findsOneWidget);
      expect(find.text('Confirm Password'), findsOneWidget);
      expect(find.text('Reset Password'), findsOneWidget);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'NewStrongPassword123');
      await tester.enterText(fields.at(1), 'NewStrongPassword123');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Reset Password'));
      await tester.pumpAndSettle();

      // Step 4: Success state
      expect(find.text('Password Reset Successfully!'), findsOneWidget);
      expect(find.text('Go to Login'), findsOneWidget);
    });
  });
}
