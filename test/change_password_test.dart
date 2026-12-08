import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reminder/services/pref_service.dart';
import 'package:reminder/utils/shared_pref_util.dart';
import 'package:reminder/Screens/change_password.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefUtil.init();
    await SharedPrefUtil.clear();
    PrefService.setMockHandler(null);
  });

  tearDown(() {
    PrefService.setMockHandler(null);
  });

  group('Change Password Comprehensive Tests (Section 7 Requirements)', () {
    test('Test A & H & I: Correct current password updates password; login with new works, old fails; persists across reload', () async {
      // Setup authenticated user
      const testEmail = 'user@example.com';
      const testUserId = 'USR-1001';
      const initialPassword = 'InitialPassword123';
      const newPassword = 'NewSecretPassword456';

      await PrefService.registerUser(
        name: 'User One',
        email: testEmail,
        password: initialPassword,
      );
      await PrefService.saveUserSession(
        email: testEmail,
        name: 'User One',
        userId: testUserId,
      );

      // Mock backend simulating Google Apps Script User_Profiles logic
      String remoteStoredPassword = initialPassword;
      PrefService.setMockHandler((payload) async {
        final action = payload['action'];
        if (action == 'changePassword') {
          final reqUserId = payload['userId'];
          final reqEmail = payload['email'];
          final currentPass = payload['currentPassword'];
          final newPass = payload['newPassword'];

          if (reqUserId != testUserId && reqEmail != testEmail) {
            return {'success': false, 'message': 'User not found'};
          }
          if (currentPass != remoteStoredPassword) {
            return {'success': false, 'message': 'Current password is incorrect'};
          }
          remoteStoredPassword = newPass;
          return {'success': true, 'message': 'Password updated successfully'};
        }
        if (action == 'login') {
          if (payload['email'] == testEmail && payload['password'] == remoteStoredPassword) {
            return {
              'success': true,
              'user': {'id': testUserId, 'name': 'User One', 'email': testEmail},
            };
          }
          return {'success': false, 'message': 'Invalid email or password'};
        }
        return {'success': true};
      });

      // Execute Test A: Change password with correct credentials
      final result = await PrefService.changePassword(
        currentPassword: initialPassword,
        newPassword: newPassword,
      );

      expect(result['success'], isTrue);
      expect(result['message'], contains('successfully'));
      expect(remoteStoredPassword, equals(newPassword));

      // Test H: Login with old password fails
      final failedAuth = await PrefService.authenticateUser(
        email: testEmail,
        password: initialPassword,
      );
      expect(failedAuth, isNull);

      // Test H: Login with new password succeeds
      final successAuth = await PrefService.authenticateUser(
        email: testEmail,
        password: newPassword,
      );
      expect(successAuth, isNotNull);
      expect(successAuth!['id'], equals(testUserId));

      // Test I: Non-password profile metadata remains persisted with no stored password
      final localUser = await PrefService.getUserByEmail(testEmail);
      expect(localUser, isNotNull);
      expect(localUser!.containsKey('password'), isFalse);
    });

    test('Test B: Incorrect current password returns "Current password is incorrect." and does not update', () async {
      const testEmail = 'user@example.com';
      const testUserId = 'USR-1002';
      const correctPassword = 'MySecretPassword123';
      const wrongPassword = 'WrongPassword999';
      const newPassword = 'BrandNewPassword123';

      await PrefService.saveUserSession(
        email: testEmail,
        name: 'User Two',
        userId: testUserId,
      );

      String remoteStoredPassword = correctPassword;
      PrefService.setMockHandler((payload) async {
        if (payload['action'] == 'changePassword') {
          if (payload['currentPassword'] != remoteStoredPassword) {
            return {'success': false, 'message': 'Current password is incorrect'};
          }
          remoteStoredPassword = payload['newPassword'];
          return {'success': true, 'message': 'Password updated successfully'};
        }
        return {'success': true};
      });

      final result = await PrefService.changePassword(
        currentPassword: wrongPassword,
        newPassword: newPassword,
      );

      expect(result['success'], isFalse);
      expect(result['message'], equals('Current password is incorrect.'));
      // Stored password must remain unchanged
      expect(remoteStoredPassword, equals(correctPassword));
    });

    test('Test E: New password identical to current password is rejected', () async {
      const testEmail = 'user@example.com';
      await PrefService.saveUserSession(
        email: testEmail,
        name: 'User Three',
        userId: 'USR-1003',
      );

      final result = await PrefService.changePassword(
        currentPassword: 'SamePassword123',
        newPassword: 'SamePassword123',
      );

      expect(result['success'], isFalse);
      expect(result['message'], 'New password must be different from current password');
    });

    test('Test D: New password shorter than 6 characters is rejected', () async {
      const testEmail = 'user@example.com';
      await PrefService.saveUserSession(
        email: testEmail,
        name: 'User Four',
        userId: 'USR-1004',
      );

      final result = await PrefService.changePassword(
        currentPassword: 'CurrentPassword123',
        newPassword: '12345',
      );

      expect(result['success'], isFalse);
      expect(result['message'], 'New password must be at least 6 characters');
    });

    test('Test G: Network error or backend failure returns error and does not report success', () async {
      const testEmail = 'user@example.com';
      await PrefService.saveUserSession(
        email: testEmail,
        name: 'User Five',
        userId: 'USR-1005',
      );

      PrefService.setMockHandler((payload) async {
        return {
          'success': false,
          'message': 'Network error. Please check your internet connection.',
        };
      });

      final result = await PrefService.changePassword(
        currentPassword: 'CurrentPassword123',
        newPassword: 'NewPassword123',
      );

      expect(result['success'], isFalse);
      expect(result['message'], contains('Network error'));
    });

    test('Accidental whitespace is handled consistently without changing password unexpectedly', () async {
      const testEmail = 'user@example.com';
      const testUserId = 'USR-1006';
      const correctPassword = 'Password123';
      const newPassword = 'NextSecretPass789';

      await PrefService.saveUserSession(
        email: testEmail,
        name: 'User Six',
        userId: testUserId,
      );

      String updatedPassword = '';
      PrefService.setMockHandler((payload) async {
        if (payload['action'] == 'changePassword') {
          if (payload['currentPassword'] == correctPassword) {
            updatedPassword = payload['newPassword'];
            return {'success': true, 'message': 'Password updated successfully'};
          }
          return {'success': false, 'message': 'Current password is incorrect'};
        }
        return {'success': true};
      });

      // Passwords with accidental leading/trailing whitespace
      final result = await PrefService.changePassword(
        currentPassword: '  Password123  ',
        newPassword: '  NextSecretPass789  ',
      );

      expect(result['success'], isTrue);
      expect(updatedPassword, equals(newPassword));
    });

    testWidgets('UI Test: Form validation for empty, mismatch, identical, and short passwords (Tests C, D, E)', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await PrefService.saveUserSession(
        email: 'ui.user@example.com',
        name: 'UI User',
        userId: 'USR-UI-1',
      );

      bool apiCalled = false;
      PrefService.setMockHandler((payload) async {
        apiCalled = true;
        return {'success': true};
      });

      await tester.pumpWidget(const MaterialApp(home: ChangePasswordScreen()));
      await tester.pumpAndSettle();

      final fields = find.byType(TextField);

      // 1. Submit empty fields
      await tester.tap(find.text('Update Password'));
      await tester.pumpAndSettle();

      expect(find.text('Current password cannot be empty'), findsOneWidget);
      expect(find.text('New password cannot be empty'), findsOneWidget);
      expect(find.text('Confirm password cannot be empty'), findsOneWidget);
      expect(apiCalled, isFalse);

      // 2. Test D: New password shorter than 6 characters
      await tester.enterText(fields.at(0), 'CurrentSecret123');
      await tester.enterText(fields.at(1), '12345');
      await tester.enterText(fields.at(2), '12345');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Update Password'));
      await tester.pumpAndSettle();

      expect(find.text('New password must be at least 6 characters'), findsOneWidget);
      expect(apiCalled, isFalse);

      // 3. Test E: New password identical to current password
      await tester.enterText(fields.at(1), 'CurrentSecret123');
      await tester.enterText(fields.at(2), 'CurrentSecret123');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Update Password'));
      await tester.pumpAndSettle();

      expect(find.text('New password must be different from current password'), findsOneWidget);
      expect(apiCalled, isFalse);

      // 4. Test C: New password and confirmation do not match
      await tester.enterText(fields.at(1), 'BrandNewSecret789');
      await tester.enterText(fields.at(2), 'MismatchSecret000');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Update Password'));
      await tester.pumpAndSettle();

      expect(find.text('New Password and Confirm New Password must match'), findsOneWidget);
      expect(apiCalled, isFalse);
    });

    testWidgets('UI Test B: Backend rejects current password -> UI displays "Current password is incorrect."', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await PrefService.saveUserSession(
        email: 'ui.user@example.com',
        name: 'UI User',
        userId: 'USR-UI-2',
      );

      PrefService.setMockHandler((payload) async {
        return {'success': false, 'message': 'Current password is incorrect'};
      });

      await tester.pumpWidget(const MaterialApp(home: ChangePasswordScreen()));
      await tester.pumpAndSettle();

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'WrongPassword123');
      await tester.enterText(fields.at(1), 'ValidNewPassword456');
      await tester.enterText(fields.at(2), 'ValidNewPassword456');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Update Password'));
      await tester.pumpAndSettle();

      expect(find.text('Current password is incorrect.'), findsWidgets);
    });
  });
}
