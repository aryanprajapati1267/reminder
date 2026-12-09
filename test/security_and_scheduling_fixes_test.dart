import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reminder/Screens/forgot_password.dart';
import 'package:reminder/Screens/home.dart';
import 'package:reminder/Screens/login.dart';
import 'package:reminder/Screens/signup.dart';
import 'package:reminder/Screens/splash.dart';
import 'package:reminder/services/alarm_service.dart';
import 'package:reminder/services/notification_service.dart';
import 'package:reminder/services/pref_service.dart';
import 'package:reminder/utils/shared_pref_util.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class _FakeLocalNotificationsPlugin extends Fake
    implements FlutterLocalNotificationsPlugin {
  final List<int> cancelledIds = [];
  bool cancelledAll = false;
  final List<Map<String, dynamic>> scheduledCalls = [];

  @override
  Future<void> cancel(int id, {String? tag}) async {
    cancelledIds.add(id);
  }

  @override
  Future<void> cancelAll() async {
    cancelledAll = true;
  }

  @override
  Future<void> zonedSchedule(
    int id,
    String? title,
    String? body,
    tz.TZDateTime scheduledDate,
    NotificationDetails notificationDetails, {
    required AndroidScheduleMode androidScheduleMode,
    DateTimeComponents? matchDateTimeComponents,
    String? payload,
  }) async {
    scheduledCalls.add({
      'id': id,
      'title': title,
      'scheduledDate': scheduledDate,
      'matchDateTimeComponents': matchDateTimeComponents,
      'payload': payload,
    });
  }

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async =>
      [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeLocalNotificationsPlugin fakePlugin;

  setUpAll(() {
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefUtil.init();
    PrefService.setMockHandler(null);
    fakePlugin = _FakeLocalNotificationsPlugin();
    NotificationService.setMockPlugin(fakePlugin);
    AlarmService.enableMockMode();
    await PrefService.setNotificationsEnabled(true);
    await PrefService.setReminderTiming('At time of event');
  });

  tearDown(() {
    PrefService.setMockHandler(null);
    NotificationService.reset();
    AlarmService.resetMock();
  });

  group('Security & Account Fixes (1-6)', () {
    test('Fix 1: resetPassword awaits server response and succeeds only on server confirmation', () async {
      bool completedRemoteCall = false;
      Map<String, dynamic>? capturedPayload;

      PrefService.setMockHandler((payload) async {
        capturedPayload = payload;
        await Future.delayed(const Duration(milliseconds: 25));
        completedRemoteCall = true;
        return {'success': false, 'message': 'Password reset verification expired'};
      });

      final failResult = await PrefService.resetPassword(
        email: 'user@example.com',
        newPassword: 'NewPassword123',
        otp: '123456',
        resetToken: 'bad-token',
      );

      expect(completedRemoteCall, isTrue);
      expect(failResult['success'], isFalse);
      expect(failResult['message'], 'Password reset verification expired');
      expect(capturedPayload?['otp'], '123456');
      expect(capturedPayload?['resetToken'], 'bad-token');

      PrefService.setMockHandler((payload) async {
        if (payload['action'] == 'resetPassword' &&
            payload['resetToken'] == 'valid-reset-token') {
          return {'success': true, 'message': 'Password reset successfully'};
        }
        return {'success': false, 'message': 'Invalid token'};
      });

      final okResult = await PrefService.resetPassword(
        email: 'user@example.com',
        newPassword: 'NewPassword123',
        otp: '123456',
        resetToken: 'valid-reset-token',
      );
      expect(okResult['success'], isTrue);
    });

    test('Fix 2: verifyOtpApi and send*OtpApi have no client-side or legacy fallbacks', () async {
      PrefService.setMockHandler((payload) async {
        if (payload['action'] == 'verifyOtp') {
          return {'success': false, 'message': 'Invalid POST action'};
        }
        if (payload['action'] == 'sendResetOtp') {
          return {'success': false, 'message': 'Invalid POST action'};
        }
        if (payload['action'] == 'sendSignupOtp') {
          return {'success': false, 'message': 'Unexpected server response'};
        }
        if (payload['action'] == 'sendLoginOtp') {
          return {'success': false, 'message': 'Empty response from server'};
        }
        return {'success': false, 'message': 'Network error'};
      });

      final verifyLegacy = await PrefService.verifyOtpApi(
        email: 'user@example.com',
        otp: '123456',
        purpose: 'signup',
      );
      expect(verifyLegacy['success'], isFalse);

      // Offline / empty server error also must NOT accept any 6-digit OTP
      PrefService.setMockHandler((_) async => {
            'success': false,
            'message': 'Empty response from server',
          });
      final verifyOffline = await PrefService.verifyOtpApi(
        email: 'user@example.com',
        otp: '654321',
        purpose: 'reset',
      );
      expect(verifyOffline['success'], isFalse);

      // sendResetOtpApi must never report sent unless server confirms
      PrefService.setMockHandler((_) async => {
            'success': false,
            'message': 'Invalid POST action',
          });
      final resetOtpLegacy = await PrefService.sendResetOtpApi('user@example.com');
      expect(resetOtpLegacy['success'], isFalse);

      PrefService.setMockHandler((_) async => {
            'success': false,
            'message': 'Network error. Please check your internet connection.',
          });
      final signupOtpOffline = await PrefService.sendSignupOtpApi('user@example.com');
      expect(signupOtpOffline['success'], isFalse);

      final loginOtpOffline = await PrefService.sendLoginOtpApi('user@example.com');
      expect(loginOtpOffline['success'], isFalse);
    });

    testWidgets('Fix 2b: SignupScreen refuses to create account without OTP when backend returns Invalid POST action', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      bool signupEndpointCalled = false;
      PrefService.setMockHandler((payload) async {
        if (payload['action'] == 'sendSignupOtp') {
          return {'success': false, 'message': 'Invalid POST action'};
        }
        if (payload['action'] == 'signup') {
          signupEndpointCalled = true;
          return {'success': true};
        }
        return {'success': false};
      });

      await tester.pumpWidget(const MaterialApp(home: SignupScreen()));
      await tester.enterText(find.widgetWithText(TextField, 'Enter your full name'), 'Jane');
      await tester.enterText(find.widgetWithText(TextField, 'Enter your email'), 'jane@example.com');
      await tester.enterText(find.widgetWithText(TextField, 'Create a password'), 'Secret123');
      await tester.enterText(find.widgetWithText(TextField, 'Re-enter your password'), 'Secret123');

      final createBtn = find.widgetWithText(ElevatedButton, 'Create Account');
      await tester.ensureVisible(createBtn);
      await tester.tap(createBtn);
      await tester.pumpAndSettle();

      expect(signupEndpointCalled, isFalse);
      expect(find.text('Invalid POST action'), findsOneWidget);
    });

    test('Fix 3: authenticateUser rejects local password fallback on failed/offline server login', () async {
      // Seed legacy local cache with a matching email & password
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'registered_users',
        jsonEncode([
          {
            'id': 'USR-LOCAL',
            'name': 'Cached User',
            'email': 'cached@example.com',
            'password': 'LegacyPassword123',
          },
        ]),
      );

      PrefService.setMockHandler((payload) async {
        if (payload['action'] == 'login') {
          return {'success': false, 'message': 'Invalid email or password'};
        }
        return {'success': false};
      });

      final failedAuth = await PrefService.authenticateUser(
        email: 'cached@example.com',
        password: 'LegacyPassword123',
      );
      expect(failedAuth, isNull);

      PrefService.setMockHandler((payload) async {
        if (payload['action'] == 'login') {
          return {
            'success': true,
            'token': 'SRV_TOK_999',
            'user': {
              'id': 'USR-LOCAL',
              'name': 'Cached User',
              'email': 'cached@example.com',
            },
          };
        }
        return {'success': false};
      });

      final okAuth = await PrefService.authenticateUser(
        email: 'cached@example.com',
        password: 'LegacyPassword123',
      );
      expect(okAuth, isNotNull);
      expect(await PrefService.getSessionToken(), 'SRV_TOK_999');
    });

    testWidgets('Fix 3b: Already logged-in user continues working offline in SplashScreen', (tester) async {
      await PrefService.saveUserSession(
        email: 'offline@example.com',
        name: 'Offline User',
        userId: 'USR-OFFLINE-1',
      );
      PrefService.setMockHandler((_) async => {
            'success': false,
            'message': 'Network error. Please check your internet connection.',
          });

      await tester.pumpWidget(const MaterialApp(home: SplashScreen(delay: Duration.zero)));
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
    });

    test('Fix 4: registerUser returns true only when server creates the account', () async {
      PrefService.setMockHandler((payload) async {
        if (payload['action'] == 'signup') {
          return {'success': false, 'message': 'Network error'};
        }
        return {'success': false};
      });

      final fail = await PrefService.registerUser(
        name: 'Fail User',
        email: 'fail@example.com',
        password: 'Password123!',
      );
      expect(fail, isFalse);
      expect(await PrefService.isEmailRegistered('fail@example.com'), isFalse);

      PrefService.setMockHandler((payload) async {
        if (payload['action'] == 'signup') {
          return {
            'success': true,
            'user': {
              'id': 'USR-NEW-1',
              'name': 'Ok User',
              'email': 'ok@example.com',
            },
          };
        }
        return {'success': false};
      });

      final ok = await PrefService.registerUser(
        name: 'Ok User',
        email: 'ok@example.com',
        password: 'Password123!',
      );
      expect(ok, isTrue);
      expect(await PrefService.getUserId(), 'USR-NEW-1');
    });

    test('Fix 5: No passwords stored in SharedPreferences, legacy passwords purged, sensitive values redacted in logs', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('password', 'legacy_single_key');
      await prefs.setString(
        'registered_users',
        jsonEncode([
          {
            'id': 'USR-MIGRATE',
            'name': 'Legacy User',
            'email': 'legacy@example.com',
            'password': 'OldPlaintextPassword',
            'profileImagePath': '/tmp/avatar.jpg',
          },
        ]),
      );

      await PrefService.purgeStoredPasswords();

      expect(prefs.containsKey('password'), isFalse);
      final cleanedRaw = prefs.getString('registered_users') ?? '';
      expect(cleanedRaw, isNot(contains('OldPlaintextPassword')));
      final usersAfterPurge = await PrefService.getRegisteredUsers();
      expect(usersAfterPurge.length, 1);
      expect(usersAfterPurge.first.containsKey('password'), isFalse);
      expect(usersAfterPurge.first['profileImagePath'], '/tmp/avatar.jpg');

      PrefService.setMockHandler((payload) async {
        final action = payload['action'];
        if (action == 'signup') {
          return {
            'success': true,
            'user': {'id': 'USR-NO-PW', 'name': 'No Pw', 'email': 'nopw@example.com'},
          };
        }
        if (action == 'login') {
          return {
            'success': true,
            'token': 'TOK-SECRET-123',
            'user': {'id': 'USR-NO-PW', 'name': 'No Pw', 'email': 'nopw@example.com'},
          };
        }
        return {'success': true};
      });

      await PrefService.registerUser(
        name: 'No Pw',
        email: 'nopw@example.com',
        password: 'SuperSecretPassword!',
      );
      await PrefService.authenticateUser(
        email: 'nopw@example.com',
        password: 'SuperSecretPassword!',
      );
      await PrefService.saveUserSession(
        email: 'nopw@example.com',
        name: 'No Pw',
        userId: 'USR-NO-PW',
        token: 'TOK-SECRET-123',
      );
      await PrefService.updateUserProfile(name: 'No Pw Updated');
      await PrefService.changePassword(
        currentPassword: 'SuperSecretPassword!',
        newPassword: 'EvenNewerPassword!',
      );
      await PrefService.resetPassword(
        email: 'nopw@example.com',
        newPassword: 'FinalResetPassword!',
        otp: '112233',
        resetToken: 'RST-999',
      );

      final rawStore = prefs.getString('registered_users') ?? '';
      expect(rawStore, isNot(contains('SuperSecretPassword!')));
      expect(rawStore, isNot(contains('EvenNewerPassword!')));
      expect(rawStore, isNot(contains('FinalResetPassword!')));
      expect(rawStore, isNot(contains('"password"')));

      final sanitized = PrefService.sanitizeForLog({
        'action': 'changePassword',
        'userId': 'USR-NO-PW',
        'currentPassword': 'OldPassword123',
        'newPassword': 'NewPassword123',
        'token': 'TOK-SECRET-123',
        'resetToken': 'RST-SECRET',
        'otp': '482910',
      });
      expect(sanitized['userId'], 'USR-NO-PW');
      expect(sanitized['currentPassword'], '***');
      expect(sanitized['newPassword'], '***');
      expect(sanitized['token'], '***');
      expect(sanitized['resetToken'], '***');
      expect(sanitized['otp'], '***');
    });

    testWidgets('Fix 6: Session tokens attached across reminder/account requests & ForgotPassword sends resetToken', (tester) async {
      final recordedRequests = <Map<String, dynamic>>[];

      PrefService.setMockHandler((payload) async {
        recordedRequests.add(Map<String, dynamic>.from(payload));
        if (payload['action'] == 'login') {
          return {
            'success': true,
            'token': 'SESSION-XYZ-777',
            'user': {
              'id': 'USR-TOK-1',
              'name': 'Token User',
              'email': 'tok@example.com',
            },
          };
        }
        if (payload['action'] == 'getReminders') {
          return {'success': true, 'reminders': []};
        }
        if (payload['action'] == 'verifyOtp') {
          return {
            'success': true,
            'message': 'OTP verified successfully',
            'resetToken': 'RESET-PROOF-555',
          };
        }
        return {'success': true};
      });

      final user = await PrefService.authenticateUser(
        email: 'tok@example.com',
        password: 'Password123!',
      );
      expect(user, isNotNull);
      await PrefService.saveUserSession(
        email: 'tok@example.com',
        name: 'Token User',
        userId: 'USR-TOK-1',
        token: user!['token']?.toString(),
      );

      await PrefService.addReminderApi(reminder: {
        'title': 'Check Token',
        'date': '2026-12-10',
        'time': '09:00 AM',
      });
      await PrefService.getRemindersApi(userId: 'USR-TOK-1');
      await PrefService.updateReminderApi(reminder: {
        'id': 'REM-1',
        'title': 'Updated Token',
        'date': '2026-12-10',
        'time': '09:00 AM',
      });
      await PrefService.deleteReminderApi(id: 'REM-1', userId: 'USR-TOK-1');
      await PrefService.changePassword(
        currentPassword: 'Password123!',
        newPassword: 'NewPassword456!',
      );
      await PrefService.logout();

      for (final action in [
        'addReminder',
        'getReminders',
        'updateReminder',
        'deleteReminder',
        'changePassword',
        'logout',
      ]) {
        final call = recordedRequests.firstWhere((r) => r['action'] == action);
        expect(call['token'], 'SESSION-XYZ-777', reason: 'Missing token on $action');
      }
      expect(await PrefService.getSessionToken(), isNull);

      // ForgotPasswordScreen forwards server resetToken from verifyOtp -> resetPassword
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(const MaterialApp(home: ForgotPasswordScreen()));
      await tester.enterText(find.byType(TextField).first, 'tok@example.com');
      await tester.tap(find.text('Send Reset Link / OTP'));
      await tester.pumpAndSettle();

      // Dedicated OTP Verification page
      expect(find.text('Verify Reset Code'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '654321');
      await tester.pump();
      await tester.tap(find.text('Verify OTP'));
      await tester.pumpAndSettle();

      // Change Password step without OTP field
      expect(find.text('Change Password'), findsOneWidget);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'NewStrongPass1');
      await tester.enterText(fields.at(1), 'NewStrongPass1');
      await tester.tap(find.text('Reset Password'));
      await tester.pumpAndSettle();

      final verifyCalls = recordedRequests.where((r) => r['action'] == 'verifyOtp').toList();
      expect(verifyCalls.length, 1);
      final resetCall = recordedRequests.lastWhere((r) => r['action'] == 'resetPassword');
      expect(resetCall['otp'], '654321');
      expect(resetCall['resetToken'], 'RESET-PROOF-555');
    });
  });

  group('Functional Fixes (7-9)', () {
    test('Fix 7: logout keeps failed pending completions tied to userId and retries on that user next login', () async {
      await PrefService.saveUserSession(
        email: 'usera@example.com',
        name: 'User A',
        userId: 'USER_A',
        token: 'TOK_A',
      );
      await PrefService.addPendingCompletion(
        'rem_fail_a',
        userId: 'USER_A',
        payload: {
          'id': 'rem_fail_a',
          'userId': 'USER_A',
          'title': 'Take Night Pill',
          'completed': true,
        },
      );

      // Sync fails during User A logout (e.g. offline)
      PrefService.setMockHandler((_) async => {
            'success': false,
            'message': 'Network error. Please check your internet connection.',
          });

      await PrefService.logout();

      // Must NOT delete failed completion!
      final queueAfterLogout = await PrefService.getPendingCompletions();
      expect(queueAfterLogout.length, 1);
      expect(queueAfterLogout.first['reminderId'], 'rem_fail_a');
      expect(queueAfterLogout.first['userId'], 'USER_A');

      // User B logs in while server is healthy: User A's item must NOT be sent or removed
      await PrefService.saveUserSession(
        email: 'userb@example.com',
        name: 'User B',
        userId: 'USER_B',
        token: 'TOK_B',
      );
      final syncedIds = <String>[];
      PrefService.setMockHandler((payload) async {
        if (payload['action'] == 'updateReminder') {
          syncedIds.add('${payload['userId']}:${payload['id']}');
        }
        return {'success': true};
      });
      await PrefService.syncPendingCompletions();
      expect(syncedIds, isEmpty);
      expect(await PrefService.isPendingCompletion('rem_fail_a'), isTrue);

      await PrefService.logout();

      // User A logs back in: failed item is synced and removed from queue
      await PrefService.saveUserSession(
        email: 'usera@example.com',
        name: 'User A',
        userId: 'USER_A',
        token: 'TOK_A_2',
      );
      await PrefService.syncPendingCompletions();

      expect(syncedIds, ['USER_A:rem_fail_a']);
      expect(await PrefService.isPendingCompletion('rem_fail_a'), isFalse);
    });

    test('Fix 8: With Alarm mode OFF, Daily, Weekly, and Custom reminders never schedule before start date', () async {
      await PrefService.setAlarmModeEnabled(false);
      // Fixed now: Tuesday 2026-12-08 10:00 AM
      NotificationService.testNow = DateTime(2026, 12, 8, 10, 0);

      // 1. Daily starting 2026-12-15 at 09:00 AM
      final futureDaily = Reminder(
        id: 'rem_future_daily',
        userId: 'u1',
        title: 'Future Daily',
        description: '',
        category: 'Personal',
        priority: 'Medium',
        date: DateTime(2026, 12, 15),
        time: const TimeOfDay(hour: 9, minute: 0),
        repeat: 'Daily',
      );
      await NotificationService.scheduleReminder(futureDaily);

      expect(fakePlugin.scheduledCalls, isNotEmpty);
      final dailyFirst = fakePlugin.scheduledCalls.first['scheduledDate'] as tz.TZDateTime;
      expect(DateTime(dailyFirst.year, dailyFirst.month, dailyFirst.day),
          equals(DateTime(2026, 12, 15)));
      for (final call in fakePlugin.scheduledCalls) {
        final dt = call['scheduledDate'] as tz.TZDateTime;
        expect(dt.isBefore(tz.TZDateTime(tz.local, 2026, 12, 15, 9, 0)), isFalse);
        expect(call['matchDateTimeComponents'], isNull);
      }

      // 2. Weekly starting 2026-12-22 (Tuesday) at 09:00 AM
      fakePlugin.scheduledCalls.clear();
      final futureWeekly = Reminder(
        id: 'rem_future_weekly',
        userId: 'u1',
        title: 'Future Weekly',
        description: '',
        category: 'Work',
        priority: 'Medium',
        date: DateTime(2026, 12, 22),
        time: const TimeOfDay(hour: 9, minute: 0),
        repeat: 'Weekly',
      );
      await NotificationService.scheduleReminder(futureWeekly);

      expect(fakePlugin.scheduledCalls, isNotEmpty);
      final weeklyFirst = fakePlugin.scheduledCalls.first['scheduledDate'] as tz.TZDateTime;
      expect(DateTime(weeklyFirst.year, weeklyFirst.month, weeklyFirst.day),
          equals(DateTime(2026, 12, 22)));
      for (final call in fakePlugin.scheduledCalls) {
        final dt = call['scheduledDate'] as tz.TZDateTime;
        expect(dt.isBefore(tz.TZDateTime(tz.local, 2026, 12, 22, 9, 0)), isFalse);
        expect(call['matchDateTimeComponents'], isNull);
      }

      // 3. Custom Mon/Wed/Fri starting Sunday 2026-12-20 at 09:00 AM -> first is Mon 2026-12-21
      fakePlugin.scheduledCalls.clear();
      final futureCustom = Reminder(
        id: 'rem_future_custom',
        userId: 'u1',
        title: 'Future Custom',
        description: '',
        category: 'Study',
        priority: 'Medium',
        date: DateTime(2026, 12, 20),
        time: const TimeOfDay(hour: 9, minute: 0),
        repeat: 'Custom: Mon, Wed, Fri',
      );
      await NotificationService.scheduleReminder(futureCustom);

      expect(fakePlugin.scheduledCalls, isNotEmpty);
      final customDates = fakePlugin.scheduledCalls
          .map((c) => c['scheduledDate'] as tz.TZDateTime)
          .map((dt) => DateTime(dt.year, dt.month, dt.day))
          .toList();
      expect(customDates.first, equals(DateTime(2026, 12, 21)));
      for (final call in fakePlugin.scheduledCalls) {
        final dt = call['scheduledDate'] as tz.TZDateTime;
        expect(dt.isBefore(tz.TZDateTime(tz.local, 2026, 12, 20, 9, 0)), isFalse);
        expect(call['matchDateTimeComponents'], isNull);
      }
    });

    test('Fix 9: Monthly reminders dated 29, 30, or 31 fire on last day of short months in both Notification mode and Alarm mode', () async {
      // A) Notification mode (Alarm mode OFF) - 31st across non-leap Feb 2026 & 30-day Apr/Jun
      await PrefService.setAlarmModeEnabled(false);
      NotificationService.testNow = DateTime(2026, 1, 31, 8, 0);

      final monthly31 = Reminder(
        id: 'rem_m31',
        userId: 'u1',
        title: 'Month End Report',
        description: '',
        category: 'Work',
        priority: 'High',
        date: DateTime(2026, 1, 31),
        time: const TimeOfDay(hour: 9, minute: 0),
        repeat: 'Monthly',
      );
      await NotificationService.scheduleReminder(monthly31);

      expect(fakePlugin.scheduledCalls.length, 6);
      final notifDates31 = fakePlugin.scheduledCalls
          .map((c) => c['scheduledDate'] as tz.TZDateTime)
          .map((dt) => DateTime(dt.year, dt.month, dt.day))
          .toList();
      expect(
        notifDates31,
        equals([
          DateTime(2026, 1, 31),
          DateTime(2026, 2, 28),
          DateTime(2026, 3, 31),
          DateTime(2026, 4, 30),
          DateTime(2026, 5, 31),
          DateTime(2026, 6, 30),
        ]),
      );
      for (final call in fakePlugin.scheduledCalls) {
        expect(call['matchDateTimeComponents'], isNull);
      }

      // B) Notification mode - 30th across leap-year Feb 2028 (29 days)
      fakePlugin.scheduledCalls.clear();
      NotificationService.testNow = DateTime(2028, 1, 30, 8, 0);
      final monthly30 = Reminder(
        id: 'rem_m30',
        userId: 'u1',
        title: 'Rent Due',
        description: '',
        category: 'Personal',
        priority: 'Medium',
        date: DateTime(2028, 1, 30),
        time: const TimeOfDay(hour: 10, minute: 0),
        repeat: 'Monthly',
      );
      await NotificationService.scheduleReminder(monthly30);
      final notifDates30 = fakePlugin.scheduledCalls
          .map((c) => c['scheduledDate'] as tz.TZDateTime)
          .map((dt) => DateTime(dt.year, dt.month, dt.day))
          .take(4)
          .toList();
      expect(
        notifDates30,
        equals([
          DateTime(2028, 1, 30),
          DateTime(2028, 2, 29),
          DateTime(2028, 3, 30),
          DateTime(2028, 4, 30),
        ]),
      );

      // C) Notification mode - 29th across non-leap Feb 2026 (28 days)
      fakePlugin.scheduledCalls.clear();
      NotificationService.testNow = DateTime(2026, 1, 29, 8, 0);
      final monthly29 = Reminder(
        id: 'rem_m29',
        userId: 'u1',
        title: 'Subscription Check',
        description: '',
        category: 'Personal',
        priority: 'Low',
        date: DateTime(2026, 1, 29),
        time: const TimeOfDay(hour: 11, minute: 0),
        repeat: 'Monthly',
      );
      await NotificationService.scheduleReminder(monthly29);
      final notifDates29 = fakePlugin.scheduledCalls
          .map((c) => c['scheduledDate'] as tz.TZDateTime)
          .map((dt) => DateTime(dt.year, dt.month, dt.day))
          .take(4)
          .toList();
      expect(
        notifDates29,
        equals([
          DateTime(2026, 1, 29),
          DateTime(2026, 2, 28),
          DateTime(2026, 3, 29),
          DateTime(2026, 4, 29),
        ]),
      );

      // D) Alarm mode ON - 29, 30, 31 clamping & restoration verified directly
      final alarmOcc29 = AlarmService.upcomingOccurrences(
        monthly29,
        now: DateTime(2026, 1, 29, 8, 0),
      ).take(4).toList();
      expect(
        alarmOcc29,
        equals([
          DateTime(2026, 1, 29, 11, 0),
          DateTime(2026, 2, 28, 11, 0),
          DateTime(2026, 3, 29, 11, 0),
          DateTime(2026, 4, 29, 11, 0),
        ]),
      );

      final alarmOcc30 = AlarmService.upcomingOccurrences(
        monthly30,
        now: DateTime(2028, 1, 30, 8, 0),
      ).take(4).toList();
      expect(
        alarmOcc30,
        equals([
          DateTime(2028, 1, 30, 10, 0),
          DateTime(2028, 2, 29, 10, 0),
          DateTime(2028, 3, 30, 10, 0),
          DateTime(2028, 4, 30, 10, 0),
        ]),
      );

      final alarmOcc31 = AlarmService.upcomingOccurrences(
        monthly31,
        now: DateTime(2026, 1, 31, 8, 0),
      ).take(6).toList();
      expect(
        alarmOcc31,
        equals([
          DateTime(2026, 1, 31, 9, 0),
          DateTime(2026, 2, 28, 9, 0),
          DateTime(2026, 3, 31, 9, 0),
          DateTime(2026, 4, 30, 9, 0),
          DateTime(2026, 5, 31, 9, 0),
          DateTime(2026, 6, 30, 9, 0),
        ]),
      );
    });

    test('Fix 10: fetchRemindersWithStatus exposes unauthorized & network errors without masking them as empty', () async {
      await PrefService.saveUserSession(
        email: 'tok@example.com',
        name: 'Token User',
        userId: 'USR-FETCH-1',
        token: 'EXPIRED_TOK',
      );

      PrefService.setMockHandler((payload) async {
        if (payload['action'] == 'getReminders') {
          return {
            'success': false,
            'unauthorized': true,
            'message': 'Unauthorized: valid session token required',
          };
        }
        return {'success': false};
      });

      final unauthRes = await PrefService.fetchRemindersWithStatus(userId: 'USR-FETCH-1');
      expect(unauthRes.success, isFalse);
      expect(unauthRes.unauthorized, isTrue);
      expect(unauthRes.message, 'Unauthorized: valid session token required');
      expect(unauthRes.reminders, isEmpty);

      PrefService.setMockHandler((_) async => {
            'success': false,
            'message': 'Network error. Please check your internet connection.',
          });
      final netRes = await PrefService.fetchRemindersWithStatus(userId: 'USR-FETCH-1');
      expect(netRes.success, isFalse);
      expect(netRes.unauthorized, isFalse);
      expect(netRes.reminders, isEmpty);
    });

    testWidgets('Fix 11: HomeScreen preserves cached reminders when refresh fails due to network error', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await PrefService.saveUserSession(
        email: 'offline@example.com',
        name: 'Offline User',
        userId: 'USR-CACHE-KEEP',
        token: 'TOK-VALID',
      );
      await PrefService.saveCachedRemindersRaw('USR-CACHE-KEEP', [
        {
          'id': 'REM-CACHED-1',
          'userId': 'USR-CACHE-KEEP',
          'title': 'Cached Morning Pill',
          'description': 'Stay visible offline',
          'category': 'Medicine',
          'priority': 'High',
          'date': DateTime.now().toIso8601String().split('T').first,
          'time': '09:00 AM',
          'repeat': 'None',
          'completed': false,
        },
      ]);

      PrefService.setMockHandler((payload) async {
        if (payload['action'] == 'getReminders') {
          return {
            'success': false,
            'message': 'Network error. Please check your internet connection.',
          };
        }
        return {'success': false};
      });

      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await tester.pumpAndSettle();

      // Cached reminder stays visible and persisted on disk despite failed refresh
      expect(find.text('Cached Morning Pill'), findsOneWidget);
      final cachedAfter = await PrefService.getCachedRemindersRaw('USR-CACHE-KEEP');
      expect(cachedAfter.length, 1);
      expect(cachedAfter.first['title'], 'Cached Morning Pill');
    });

    testWidgets('Fix 12: HomeScreen redirects to LoginScreen with notice and keeps pending completions on unauthorized refresh', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // Simulate legacy session without sessionToken + pending offline completion
      await PrefService.saveUserSession(
        email: 'legacy@example.com',
        name: 'Legacy User',
        userId: 'USR-UNAUTH-1',
      );
      await PrefService.addPendingCompletion(
        'REM-PEND-1',
        userId: 'USR-UNAUTH-1',
        payload: {'id': 'REM-PEND-1', 'userId': 'USR-UNAUTH-1', 'completed': true},
      );
      await PrefService.saveCachedRemindersRaw('USR-UNAUTH-1', [
        {
          'id': 'REM-OLD-1',
          'userId': 'USR-UNAUTH-1',
          'title': 'Old Reminder',
          'description': '',
          'category': 'Personal',
          'priority': 'Medium',
          'date': DateTime.now().toIso8601String().split('T').first,
          'time': '10:00 AM',
          'repeat': 'None',
          'completed': false,
        },
      ]);

      PrefService.setMockHandler((payload) async {
        if (payload['action'] == 'getReminders') {
          return {
            'success': false,
            'unauthorized': true,
            'message': 'Unauthorized: valid session token required',
          };
        }
        return {'success': false, 'unauthorized': true};
      });

      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(
        find.text('Unauthorized: valid session token required. Please sign in again.'),
        findsOneWidget,
      );
      expect(await PrefService.isLoggedIn(), isFalse);
      expect(await PrefService.getSessionToken(), isNull);
      // Offline pending completions survive session reset for next login
      final pending = await PrefService.getPendingCompletions();
      expect(pending.any((p) => p['reminderId'] == 'REM-PEND-1'), isTrue);
    });

    test('Fix 13: HomeScreen.parseDate and parseTime convert UTC ISO strings to local and handle Sheet display formats', () {
      // Plain text & apostrophe-escaped dates/times
      expect(HomeScreen.parseDate('2026-12-09'), DateTime(2026, 12, 9));
      expect(HomeScreen.parseDate("'2026-12-09"), DateTime(2026, 12, 9));
      expect(HomeScreen.parseDate('09/12/2026'), DateTime(2026, 12, 9));
      expect(HomeScreen.parseTime('9:50 AM'), const TimeOfDay(hour: 9, minute: 50));
      expect(HomeScreen.parseTime("'9:50:00 PM"), const TimeOfDay(hour: 21, minute: 50));
      expect(HomeScreen.parseTime('18:24'), const TimeOfDay(hour: 18, minute: 24));

      // Legacy UTC ISO strings must be converted to local time instead of slicing UTC digits
      const utcDateSample = '2026-12-08T18:30:00.000Z';
      final expectedDateLocal = DateTime.parse(utcDateSample).toLocal();
      expect(
        HomeScreen.parseDate(utcDateSample),
        DateTime(expectedDateLocal.year, expectedDateLocal.month, expectedDateLocal.day),
      );

      const utcTimeSample = '2026-12-09T04:20:00.000Z';
      final expectedTimeLocal = DateTime.parse(utcTimeSample).toLocal();
      expect(
        HomeScreen.parseTime(utcTimeSample),
        TimeOfDay(hour: expectedTimeLocal.hour, minute: expectedTimeLocal.minute),
      );
    });
  });
}
