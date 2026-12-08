import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reminder/Screens/home.dart';
import 'package:reminder/services/notification_service.dart';
import 'package:reminder/services/pref_service.dart';
import 'package:reminder/utils/repeat_util.dart';
import 'package:reminder/utils/shared_pref_util.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

/// Fake FlutterLocalNotificationsPlugin for testing scheduling calls without Android runtime
class FakeFlutterLocalNotificationsPlugin extends Fake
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
      'body': body,
      'scheduledDate': scheduledDate,
      'matchDateTimeComponents': matchDateTimeComponents,
      'payload': payload,
    });
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    tz.initializeTimeZones();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefUtil.init();
    await PrefService.setNotificationsEnabled(true);
    await PrefService.setAlarmModeEnabled(false);
  });

  group('Custom Repeat - RepeatUtil Tests', () {
    test('1. Example selection is Monday, Wednesday, and Friday', () {
      expect(RepeatUtil.exampleDays, [
        DateTime.monday,
        DateTime.wednesday,
        DateTime.friday,
      ]);
    });

    test('2. Formats selected days consistently for Google Sheets Repeat column', () {
      // Monday, Wednesday, Friday
      final formatted1 = RepeatUtil.formatCustomRepeat([
        DateTime.friday,
        DateTime.monday,
        DateTime.wednesday,
      ]);
      expect(formatted1, 'Custom: Mon, Wed, Fri');

      // Single day
      final formatted2 = RepeatUtil.formatCustomRepeat([DateTime.tuesday]);
      expect(formatted2, 'Custom: Tue');

      // All 7 days
      final formatted3 = RepeatUtil.formatCustomRepeat([1, 2, 3, 4, 5, 6, 7]);
      expect(formatted3, 'Custom: Mon, Tue, Wed, Thu, Fri, Sat, Sun');

      // Empty selection returns 'None'
      final formattedEmpty = RepeatUtil.formatCustomRepeat([]);
      expect(formattedEmpty, 'None');
    });

    test('3. Parses and loads saved repeat days across various formats', () {
      // Standard saved format
      final days1 = RepeatUtil.parseCustomRepeatDays('Custom: Mon, Wed, Fri');
      expect(days1, [DateTime.monday, DateTime.wednesday, DateTime.friday]);

      // Two days
      final days2 = RepeatUtil.parseCustomRepeatDays('Custom: Tue, Thu');
      expect(days2, [DateTime.tuesday, DateTime.thursday]);

      // Full weekday names
      final days3 = RepeatUtil.parseCustomRepeatDays('Custom: Monday, Friday');
      expect(days3, [DateTime.monday, DateTime.friday]);

      // Parentheses format
      final days4 = RepeatUtil.parseCustomRepeatDays('Custom (Mon, Wed, Fri)');
      expect(days4, [DateTime.monday, DateTime.wednesday, DateTime.friday]);

      // Plain comma-separated list
      final days5 = RepeatUtil.parseCustomRepeatDays('Mon, Tue, Sun');
      expect(days5, [DateTime.monday, DateTime.tuesday, DateTime.sunday]);

      // Non-custom repeats return empty list
      expect(RepeatUtil.parseCustomRepeatDays('None'), isEmpty);
      expect(RepeatUtil.parseCustomRepeatDays('Daily'), isEmpty);
      expect(RepeatUtil.parseCustomRepeatDays('Weekly'), isEmpty);
      expect(RepeatUtil.parseCustomRepeatDays('Monthly'), isEmpty);
      expect(RepeatUtil.parseCustomRepeatDays(''), isEmpty);
      expect(RepeatUtil.parseCustomRepeatDays(null), isEmpty);
    });

    test('4. Correctly identifies custom repeat vs standard repeat values', () {
      expect(RepeatUtil.isCustomRepeat('Custom: Mon, Wed, Fri'), isTrue);
      expect(RepeatUtil.isCustomRepeat('Custom: Tue'), isTrue);
      expect(RepeatUtil.isCustomRepeat('Mon, Wed, Fri'), isTrue);

      expect(RepeatUtil.isCustomRepeat('None'), isFalse);
      expect(RepeatUtil.isCustomRepeat('Daily'), isFalse);
      expect(RepeatUtil.isCustomRepeat('Weekly'), isFalse);
      expect(RepeatUtil.isCustomRepeat('Monthly'), isFalse);
      expect(RepeatUtil.isCustomRepeat(''), isFalse);
      expect(RepeatUtil.isCustomRepeat(null), isFalse);
    });
  });

  group('NotificationService Scheduling & Cancellation Tests', () {
    late FakeFlutterLocalNotificationsPlugin fakePlugin;

    setUp(() {
      fakePlugin = FakeFlutterLocalNotificationsPlugin();
      NotificationService.setMockPlugin(fakePlugin);
    });

    tearDown(() {
      NotificationService.reset();
    });

    test('5. Generates deterministic, collision-resistant notification IDs', () {
      final baseId1 = NotificationService.getBaseNotificationId('REM-1001');
      final baseId2 = NotificationService.getBaseNotificationId('REM-1001');
      expect(baseId1, equals(baseId2));

      // Day slot IDs
      final monId = NotificationService.getNotificationId('REM-1001', DateTime.monday);
      final wedId = NotificationService.getNotificationId('REM-1001', DateTime.wednesday);
      final friId = NotificationService.getNotificationId('REM-1001', DateTime.friday);

      expect(monId, isNot(equals(wedId)));
      expect(wedId, isNot(equals(friId)));
      expect(monId % 10, equals(DateTime.monday));
      expect(wedId % 10, equals(DateTime.wednesday));
      expect(friId % 10, equals(DateTime.friday));
    });

    test('6. Calculates next instance of weekday and time accurately', () {
      final baseTuesday = DateTime(2026, 10, 20, 10, 0); // Tuesday 10:00 AM
      final time = const TimeOfDay(hour: 14, minute: 30); // 2:30 PM

      // Target Wednesday (next day)
      final wed = NotificationService.nextInstanceOfWeekdayAndTime(
        DateTime.wednesday,
        time,
        relativeTo: baseTuesday,
      );
      expect(wed.weekday, DateTime.wednesday);
      expect(wed.hour, 14);
      expect(wed.minute, 30);
      expect(wed.day, 21);

      // Target Tuesday earlier time (10:00 AM when base is 10:00 AM -> must schedule next week)
      final nextTue = NotificationService.nextInstanceOfWeekdayAndTime(
        DateTime.tuesday,
        const TimeOfDay(hour: 9, minute: 0),
        relativeTo: baseTuesday,
      );
      expect(nextTue.weekday, DateTime.tuesday);
      expect(nextTue.day, 27); // 7 days later
    });

    test('7. Schedules notifications for each selected weekday in Custom Repeat', () async {
      final reminder = Reminder(
        id: 'REM-TEST-1',
        userId: 'user_1',
        title: 'Team Standup',
        description: 'Standup discussion',
        category: 'Work',
        priority: 'High',
        date: DateTime(2026, 10, 20),
        time: const TimeOfDay(hour: 9, minute: 30),
        repeat: 'Custom: Mon, Wed, Fri',
        completed: false,
      );

      await NotificationService.scheduleReminder(reminder);

      // Should have scheduled exactly 3 notifications (Mon, Wed, Fri)
      expect(fakePlugin.scheduledCalls.length, 3);

      final scheduledDays = fakePlugin.scheduledCalls.map((c) {
        final dt = c['scheduledDate'] as tz.TZDateTime;
        return dt.weekday;
      }).toList();

      expect(scheduledDays, containsAll([DateTime.monday, DateTime.wednesday, DateTime.friday]));

      for (final call in fakePlugin.scheduledCalls) {
        expect(call['title'], 'Team Standup');
        expect(call['matchDateTimeComponents'], DateTimeComponents.dayOfWeekAndTime);
      }
    });

    test('8. Prevents duplicate scheduled notifications by cancelling old slots first', () async {
      final reminder = Reminder(
        id: 'REM-DUP-TEST',
        userId: 'user_1',
        title: 'Workout',
        description: 'Gym session',
        category: 'Health',
        priority: 'Medium',
        date: DateTime(2026, 10, 20),
        time: const TimeOfDay(hour: 7, minute: 0),
        repeat: 'Custom: Tue, Thu',
        completed: false,
      );

      // Schedule first time
      await NotificationService.scheduleReminder(reminder);
      expect(fakePlugin.scheduledCalls.length, 2);

      // Schedule second time (simulating repeated sync or double tap)
      await NotificationService.scheduleReminder(reminder);

      // Old slots (0..7) were cancelled before rescheduling
      expect(fakePlugin.cancelledIds.length, greaterThanOrEqualTo(8));
      // Total calls were made cleanly
      expect(fakePlugin.scheduledCalls.length, 4); // 2 in first + 2 in second
    });

    test('9. Cancels notifications when reminder is completed', () async {
      final reminder = Reminder(
        id: 'REM-COMPLETED',
        userId: 'user_1',
        title: 'Pay Bills',
        description: 'Monthly electricity bill',
        category: 'Personal',
        priority: 'High',
        date: DateTime(2026, 10, 20),
        time: const TimeOfDay(hour: 18, minute: 0),
        repeat: 'Custom: Mon, Wed, Fri',
        completed: true, // Completed
      );

      await NotificationService.scheduleReminder(reminder);

      // No scheduled calls should be made for completed reminder
      expect(fakePlugin.scheduledCalls, isEmpty);
      // Cancellation for slots 0..8 must have been triggered
      expect(fakePlugin.cancelledIds.length, 9);
    });

    test('10. Cancels notifications when reminder is deleted', () async {
      await NotificationService.cancelReminderNotifications('REM-DELETED-1');
      expect(fakePlugin.cancelledIds.length, 9);

      final baseId = NotificationService.getBaseNotificationId('REM-DELETED-1');
      for (int i = 0; i <= 8; i++) {
        expect(fakePlugin.cancelledIds, contains(baseId * 10 + i));
      }
    });

    test('11. Cancels all notifications when notifications disabled in settings', () async {
      await PrefService.setNotificationsEnabled(false);

      final reminder = Reminder(
        id: 'REM-NOTIF-DISABLED',
        userId: 'user_1',
        title: 'Read Book',
        description: 'Chapter 4',
        category: 'Study',
        priority: 'Low',
        date: DateTime(2026, 10, 20),
        time: const TimeOfDay(hour: 20, minute: 0),
        repeat: 'Custom: Mon, Fri',
        completed: false,
      );

      await NotificationService.scheduleReminder(reminder);

      // None scheduled because notifications are disabled
      expect(fakePlugin.scheduledCalls, isEmpty);
      expect(fakePlugin.cancelledIds.length, 9);
    });
  });
}
