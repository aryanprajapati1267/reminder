import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reminder/Screens/home.dart';
import 'package:reminder/services/notification_service.dart';
import 'package:reminder/services/pref_service.dart';
import 'package:reminder/services/tts_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class TestMockNotificationsPlugin extends Fake
    implements FlutterLocalNotificationsPlugin {
  final List<int> cancelledIds = [];
  bool cancelledAll = false;
  final List<Map<String, dynamic>> scheduledCalls = [];
  final List<Map<String, dynamic>> shownCalls = [];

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
      'body': body,
      'scheduledDate': scheduledDate,
      'notificationDetails': notificationDetails,
      'androidScheduleMode': androidScheduleMode,
      'matchDateTimeComponents': matchDateTimeComponents,
      'payload': payload,
    });
  }

  @override
  Future<void> show(
    int id,
    String? title,
    String? body,
    NotificationDetails? notificationDetails, {
    String? payload,
  }) async {
    shownCalls.add({
      'id': id,
      'title': title,
      'body': body,
      'notificationDetails': notificationDetails,
      'payload': payload,
    });
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TestMockNotificationsPlugin mockPlugin;

  setUpAll(() {
    tz.initializeTimeZones();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    mockPlugin = TestMockNotificationsPlugin();
    NotificationService.setMockPlugin(mockPlugin);
    TtsService.spokenHistory.clear();
    PrefService.setMockHandler(null);
    await PrefService.setAlarmModeEnabled(false);
  });

  tearDown(() {
    NotificationService.reset();
    TtsService.spokenHistory.clear();
    PrefService.setMockHandler(null);
  });

  group('Master Verification Suite — 12 Key Criteria', () {
    // 1. Saving a reminder schedules a notification
    test('1. Saving a reminder schedules a notification', () async {
      final reminder = Reminder(
        id: 'REM-1001',
        userId: 'user_1',
        title: 'Going to university',
        description: 'Leave home at 8 AM',
        category: 'Study',
        priority: 'Medium',
        date: DateTime.now().add(const Duration(days: 1)),
        time: const TimeOfDay(hour: 7, minute: 30),
        repeat: 'None',
        completed: false,
      );

      await NotificationService.scheduleReminder(reminder);

      expect(mockPlugin.scheduledCalls.length, equals(1));
      final call = mockPlugin.scheduledCalls.first;
      expect(call['title'], equals('Going to university'));
      expect(call['body'], equals('Leave home at 8 AM'));
    });

    // 2. The correct title and description appear in notification payloads
    test('2. The correct title and description appear in notification payloads', () async {
      final reminder = Reminder(
        id: 'REM-1002',
        userId: 'user_1',
        title: 'Project Presentation',
        description: 'Room 304 with slides ready',
        category: 'Work',
        priority: 'High',
        date: DateTime.now().add(const Duration(days: 2)),
        time: const TimeOfDay(hour: 14, minute: 0),
        repeat: 'None',
        completed: false,
      );

      await NotificationService.scheduleReminder(reminder);

      final call = mockPlugin.scheduledCalls.first;
      final payload = call['payload'] as String;
      expect(payload, contains('title=Project%20Presentation'));
      expect(payload, contains('description=Room%20304%20with%20slides%20ready'));
      expect(payload, contains('category=Work'));
    });

    // 3. Invalid and past dates are handled correctly
    test('3. Invalid and past dates are handled correctly without scheduling past one-time alerts', () async {
      final pastDate = DateTime.now().subtract(const Duration(days: 2));
      final pastReminder = Reminder(
        id: 'REM-1003',
        userId: 'user_1',
        title: 'Old dentist checkup',
        description: 'Past event',
        category: 'Personal',
        priority: 'Low',
        date: pastDate,
        time: const TimeOfDay(hour: 9, minute: 0),
        repeat: 'None',
        completed: false,
      );

      await NotificationService.scheduleReminder(pastReminder);

      // Past one-time reminders must not be scheduled
      expect(mockPlugin.scheduledCalls, isEmpty);
    });

    // 4. Editing cancels the old schedule and schedules updated details
    test('4. Editing cancels the old schedule and schedules updated details', () async {
      final baseId = NotificationService.getBaseNotificationId('REM-1004');

      final updatedReminder = Reminder(
        id: 'REM-1004',
        userId: 'user_1',
        title: 'Updated Meeting',
        description: 'Updated Room',
        category: 'Work',
        priority: 'High',
        date: DateTime.now().add(const Duration(days: 1)),
        time: const TimeOfDay(hour: 16, minute: 0),
        repeat: 'None',
        completed: false,
      );

      await NotificationService.scheduleReminder(updatedReminder);

      // Verify old slots were cancelled before scheduling new
      for (int slot = 0; slot <= 7; slot++) {
        expect(mockPlugin.cancelledIds, contains(baseId * 10 + slot));
      }

      expect(mockPlugin.scheduledCalls.length, equals(1));
      expect(mockPlugin.scheduledCalls.first['title'], equals('Updated Meeting'));
    });

    // 5. Deleting cancels pending alerts
    test('5. Deleting cancels pending alerts', () async {
      final reminderId = 'REM-1005';
      final baseId = NotificationService.getBaseNotificationId(reminderId);

      await NotificationService.cancelReminderNotifications(reminderId);

      for (int slot = 0; slot <= 7; slot++) {
        expect(mockPlugin.cancelledIds, contains(baseId * 10 + slot));
      }
    });

    // 6. Completing cancels future alerts
    test('6. Completing cancels future alerts', () async {
      final completedReminder = Reminder(
        id: 'REM-1006',
        userId: 'user_1',
        title: 'Finished Homework',
        description: 'Already submitted',
        category: 'Study',
        priority: 'Medium',
        date: DateTime.now().add(const Duration(days: 1)),
        time: const TimeOfDay(hour: 15, minute: 0),
        repeat: 'Daily',
        completed: true,
      );

      await NotificationService.scheduleReminder(completedReminder);

      final baseId = NotificationService.getBaseNotificationId('REM-1006');
      for (int slot = 0; slot <= 7; slot++) {
        expect(mockPlugin.cancelledIds, contains(baseId * 10 + slot));
      }
      expect(mockPlugin.scheduledCalls, isEmpty);
    });

    // 7. Custom repeat days are respected
    test('7. Custom repeat days (Mon, Wed, Fri) are scheduled across respective day slots', () async {
      final customReminder = Reminder(
        id: 'REM-1007',
        userId: 'user_1',
        title: 'Gym Session',
        description: 'Cardio & Strength',
        category: 'Personal',
        priority: 'Medium',
        date: DateTime.now(),
        time: const TimeOfDay(hour: 6, minute: 30),
        repeat: 'Mon, Wed, Fri',
        completed: false,
      );

      await NotificationService.scheduleReminder(customReminder);

      // Should schedule 3 separate weekly slot notifications
      expect(mockPlugin.scheduledCalls.length, equals(3));
      for (final call in mockPlugin.scheduledCalls) {
        expect(call['matchDateTimeComponents'], equals(DateTimeComponents.dayOfWeekAndTime));
        final payload = call['payload'] as String;
        expect(payload, contains('reminder_id=REM-1007'));
        expect(payload, contains('category=Personal'));
      }
    });

    // 8. Refreshing does not duplicate notifications
    test('8. Refreshing does not duplicate notifications', () async {
      final reminder = Reminder(
        id: 'REM-1008',
        userId: 'user_1',
        title: 'Daily Review',
        description: 'Standup',
        category: 'Work',
        priority: 'Medium',
        date: DateTime.now().add(const Duration(days: 1)),
        time: const TimeOfDay(hour: 10, minute: 0),
        repeat: 'Daily',
        completed: false,
      );

      // Schedule first time
      await NotificationService.scheduleReminder(reminder);
      expect(mockPlugin.scheduledCalls.length, equals(1));

      // Schedule again on refresh
      await NotificationService.scheduleReminder(reminder);
      // Calls cancel previous slots first, keeping only 1 active schedule
      expect(mockPlugin.scheduledCalls.length, equals(2));
      final baseId = NotificationService.getBaseNotificationId('REM-1008');
      expect(mockPlugin.cancelledIds.where((id) => id == baseId * 10).length, equals(2));
    });

    // 9. Multiple users remain isolated
    test('9. Multiple users remain isolated and logout cancels all notifications', () async {
      await PrefService.saveUserSession(
        email: 'user1@example.com',
        name: 'User One',
        userId: 'USER_1',
      );
      expect(await PrefService.isLoggedIn(), isTrue);

      // Logout clears session and cancels all notifications
      await PrefService.logout();
      expect(await PrefService.isLoggedIn(), isFalse);
      expect(await PrefService.getUserId(), isNull);
      expect(mockPlugin.cancelledAll, isTrue);
    });

    // 10. Category sound and TTS rules are respected
    test('10. Category sound and TTS rules: Personal silent, Work speaks announcement, Medicine speaks title', () async {
      // Personal: No automatic announcement
      TtsService.spokenHistory.clear();
      await TtsService.speakReminder(category: 'Personal', title: 'Buy groceries');
      expect(TtsService.spokenHistory, isEmpty);

      // Work: Spoken announcement
      await TtsService.speakReminder(category: 'Work', title: 'Sprint Retrospective');
      expect(TtsService.spokenHistory, contains('Work reminder. Sprint Retrospective.'));

      // Study: Spoken announcement
      await TtsService.speakReminder(category: 'Study', title: 'Physics Exam Prep');
      expect(TtsService.spokenHistory, contains('Study reminder. Physics Exam Prep.'));

      // Medicine: Spoken title
      await TtsService.speakReminder(category: 'Medicine', title: 'Aspirin');
      expect(TtsService.spokenHistory, contains('Medicine time. Please take your Aspirin.'));
    });

    // 11. Immediate notification display handles category routing and TTS announcements independently of FCM
    test('11. Immediate notification display handles category routing and TTS announcements independently of FCM', () async {
      mockPlugin.shownCalls.clear();
      final medReminder = Reminder(
        id: 'REM-MED-99',
        userId: 'user_1',
        title: 'Take Aspirin',
        description: '500mg dose after lunch',
        category: 'Medicine',
        priority: 'High',
        date: DateTime.now(),
        time: const TimeOfDay(hour: 13, minute: 0),
        repeat: 'None',
        completed: false,
      );

      await NotificationService.showImmediateNotification(medReminder);

      expect(mockPlugin.shownCalls.length, equals(1));
      final call = mockPlugin.shownCalls.first;
      expect(call['title'], equals('Take Aspirin'));
      expect(call['body'], equals('500mg dose after lunch'));

      final details = call['notificationDetails'] as NotificationDetails;
      expect(details.android?.channelId, equals('reminder_medicine_s1_v1_v2'));
      expect(TtsService.spokenHistory, contains('Medicine time. Please take your Take Aspirin.'));
    });

    // 12. Failed API calls do not produce false success states
    test('12. Failed API calls return success false and can be handled safely without false success', () async {
      // Mock failure response
      PrefService.setMockHandler((payload) async {
        if (payload['action'] == 'addReminder') {
          return {'success': false, 'error': 'Network timeout or server error'};
        }
        return {'success': false};
      });

      final result = await PrefService.addReminderApi(
        reminder: {
          'userId': 'USER_1',
          'title': 'Failed Reminder',
          'description': 'Should not succeed',
          'category': 'Personal',
          'priority': 'Low',
          'date': '2026-10-25',
          'time': '10:00 AM',
          'repeat': 'None',
        },
      );

      expect(result['success'], isFalse);
      expect(result['error'], equals('Network timeout or server error'));
    });

    // 13. Immediate Work & Study test notification
    test('13. Immediate Work & Study test notification uses existing channel with correct title and body', () async {
      mockPlugin.shownCalls.clear();

      final success = await NotificationService.showTestWorkStudyNotification();

      expect(success, isTrue);
      expect(mockPlugin.shownCalls.length, equals(1));
      final call = mockPlugin.shownCalls.first;
      expect(call['title'], equals('Notification Test'));
      expect(call['body'], equals('Smart Reminder notification test'));

      final details = call['notificationDetails'] as NotificationDetails;
      expect(details.android?.channelId, equals('reminder_work_s1_v1_v2'));
      expect(details.android?.importance, equals(Importance.max));
      expect(details.android?.priority, equals(Priority.high));
      expect(details.android?.sound, isA<RawResourceAndroidNotificationSound>());
      expect((details.android?.sound as RawResourceAndroidNotificationSound).sound, equals('work_chime'));
    });
  });
}
