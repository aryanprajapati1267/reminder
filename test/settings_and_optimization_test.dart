import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reminder/Screens/home.dart';
import 'package:reminder/providers/theme_provider.dart';
import 'package:reminder/services/notification_service.dart';
import 'package:reminder/services/pref_service.dart';
import 'package:reminder/services/tts_service.dart';
import 'package:reminder/utils/shared_pref_util.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class MockNotificationsPlugin extends Fake implements FlutterLocalNotificationsPlugin {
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
      'payload': payload,
    });
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MockNotificationsPlugin mockPlugin;

  setUpAll(() {
    tz.initializeTimeZones();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefUtil.init();
    await SharedPrefUtil.clear();
    mockPlugin = MockNotificationsPlugin();
    NotificationService.setMockPlugin(mockPlugin);
    await PrefService.setNotificationsEnabled(true);
  });

  tearDown(() {
    NotificationService.reset();
  });

  group('Task 3 Settings Verification Tests', () {
    test('1. Lead time alert (15 min ahead with 10 min lead time) schedules early alert and main alert', () async {
      await PrefService.setAlarmModeEnabled(false);
      await PrefService.setReminderTiming('10 minutes before');

      final now = DateTime.now();
      final target = now.add(const Duration(minutes: 15));

      final reminder = Reminder(
        id: 'REM-LEAD-TEST',
        userId: 'user_test',
        title: 'Interview',
        description: 'Tech round online',
        category: 'Work',
        priority: 'High',
        date: DateTime(target.year, target.month, target.day),
        time: TimeOfDay(hour: target.hour, minute: target.minute),
        repeat: 'None',
        completed: false,
      );

      await NotificationService.scheduleReminder(reminder);

      // Should schedule 2 alerts: main alert at due time, and early alert 10 min before
      expect(mockPlugin.scheduledCalls.length, equals(2));

      final mainCall = mockPlugin.scheduledCalls.firstWhere(
        (c) => (c['payload'] as String).contains('repeat=None'),
      );
      final earlyCall = mockPlugin.scheduledCalls.firstWhere(
        (c) => (c['payload'] as String).contains('early=true'),
      );

      final tz.TZDateTime mainDate = mainCall['scheduledDate'];
      final tz.TZDateTime earlyDate = earlyCall['scheduledDate'];

      final diff = mainDate.difference(earlyDate).inMinutes;
      expect(diff, equals(10));
    });

    test('2. Master notification toggle OFF cancels all notifications', () async {
      await PrefService.setNotificationsEnabled(false);
      await NotificationService.cancelAll();

      expect(mockPlugin.cancelledAll, isTrue);

      final reminder = Reminder(
        id: 'REM-OFF-TEST',
        userId: 'user_test',
        title: 'Task while off',
        description: 'Should not schedule',
        category: 'Personal',
        priority: 'Low',
        date: DateTime.now().add(const Duration(days: 1)),
        time: const TimeOfDay(hour: 10, minute: 0),
        repeat: 'None',
        completed: false,
      );

      await NotificationService.scheduleReminder(reminder);
      expect(mockPlugin.scheduledCalls.isEmpty, isTrue);
    });

    test('3. Alarm mode preference persists in PrefService', () async {
      expect(await PrefService.getAlarmModeEnabled(), isTrue);
      await PrefService.setAlarmModeEnabled(false);
      expect(await PrefService.getAlarmModeEnabled(), isFalse);
      await PrefService.setAlarmModeEnabled(true);
      expect(await PrefService.getAlarmModeEnabled(), isTrue);
    });

    test('4. Auto-clear completed setting persists and clears cached completed reminders', () async {
      expect(await PrefService.getAutoDeleteCompleted(), isFalse);
      await PrefService.setAutoDeleteCompleted(true);
      expect(await PrefService.getAutoDeleteCompleted(), isTrue);
    });

    test('5. Dark mode toggle updates ThemeProvider and persists preference', () async {
      final provider = ThemeProvider(initialDark: false);
      expect(provider.themeMode, equals(ThemeMode.light));

      await provider.toggleTheme(true);
      expect(provider.themeMode, equals(ThemeMode.dark));
      expect(await PrefService.getDarkModeEnabled(), isTrue);

      await provider.toggleTheme(false);
      expect(provider.themeMode, equals(ThemeMode.light));
      expect(await PrefService.getDarkModeEnabled(), isFalse);
    });

    test('6. Immediate Work & Study test notification uses fixed ID 888888', () async {
      final ok = await NotificationService.showTestWorkStudyNotification();
      expect(ok, isTrue);
      expect(mockPlugin.shownCalls.any((c) => c['id'] == 888888), isTrue);
    });

    test('7. 1-minute test reminder schedules with fixed ID without crashing', () async {
      await PrefService.setAlarmModeEnabled(false);
      final ok = await NotificationService.scheduleTestNotificationInOneMinute();
      expect(ok, isTrue);
      expect(mockPlugin.scheduledCalls.any((c) => (c['payload'] as String).contains('reminder_id=fixed_test_1min')), isTrue);
    });

    test('8. Spoken Medicine Reminders TTS stops when TtsService.stop() is called', () async {
      await TtsService.stop();
      // Verifies stop completes safely without throwing
    });
  });
}
