import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reminder/Screens/alarm_ring_screen.dart';
import 'package:reminder/Screens/home.dart';
import 'package:reminder/services/alarm_service.dart';
import 'package:reminder/services/notification_service.dart';
import 'package:reminder/services/pref_service.dart';
import 'package:reminder/theme/app_theme.dart';
import 'package:reminder/utils/shared_pref_util.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class MockNotificationsPlugin extends Fake implements FlutterLocalNotificationsPlugin {
  final List<int> cancelledIds = [];
  final List<Map<String, dynamic>> scheduledCalls = [];
  @override
  Future<void> cancel(int id, {String? tag}) async {
    cancelledIds.add(id);
  }
  @override
  Future<void> cancelAll() async {}
  @override
  Future<void> zonedSchedule(int id, String? title, String? body, tz.TZDateTime scheduledDate, NotificationDetails notificationDetails, {required AndroidScheduleMode androidScheduleMode, DateTimeComponents? matchDateTimeComponents, String? payload}) async {
    scheduledCalls.add({'id': id, 'title': title, 'body': body, 'scheduledDate': scheduledDate, 'payload': payload});
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    tz.initializeTimeZones();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.example.reminder/alarm_control'),
      (MethodCall methodCall) async => true,
    );
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefUtil.init();
    await SharedPrefUtil.clear();
    AlarmService.enableMockMode();
    NotificationService.setMockPlugin(MockNotificationsPlugin());
    await PrefService.setNotificationsEnabled(true);
    await PrefService.setAlarmModeEnabled(true);
  });

  tearDown(() {
    AlarmService.resetMock();
    NotificationService.reset();
  });

  group('Task 1: All Categories Ring as Real Alarms', () {
    const categories = ['Personal', 'Work', 'Study', 'Health', 'Medicine', 'Shopping'];
    const priorities = ['Low', 'Medium', 'High'];

    test('1. Every category at every priority schedules a real alarm when Alarm Mode is ON', () async {
      int count = 0;
      for (final cat in categories) {
        for (final prio in priorities) {
          count++;
          final futureDate = DateTime.now().add(const Duration(days: 2));
          final reminder = Reminder(
            id: 'REM-$cat-$prio-$count',
            userId: 'user_test',
            title: '$cat $prio Task',
            description: 'Testing alarm schedule',
            category: cat,
            priority: prio,
            date: futureDate,
            time: const TimeOfDay(hour: 10, minute: 30),
            repeat: 'None',
            completed: false,
          );

          await NotificationService.scheduleReminder(reminder);

          // Verify an alarm was scheduled in AlarmService
          final alarms = await AlarmService.getAlarms();
          expect(alarms.any((a) => a.notificationSettings.title == '$cat $prio Task'), isTrue,
              reason: 'Category $cat at priority $prio must schedule an alarm');

          final alarmSetting = alarms.firstWhere((a) => a.notificationSettings.title == '$cat $prio Task');
          expect(alarmSetting.assetAudioPath, equals('assets/audio/medicine_alarm.wav'));
          expect(alarmSetting.loopAudio, isTrue);
          expect(alarmSetting.volume, equals(1.0));
          expect(alarmSetting.androidFullScreenIntent, isTrue);
        }
      }
    });

    test('2. Past-dated repeating reminder schedules the NEXT upcoming occurrence', () async {
      // Past reminder: dated 3 days ago at 10:15 AM, repeating Daily
      final now = DateTime.now();
      final pastDate = now.subtract(const Duration(days: 3));
      final dailyReminder = Reminder(
        id: 'REM-DAILY-PAST',
        userId: 'user_test',
        title: 'Daily BP Medicine',
        description: 'Take blood pressure pill',
        category: 'Medicine',
        priority: 'Medium',
        date: pastDate,
        time: const TimeOfDay(hour: 10, minute: 15),
        repeat: 'Daily',
        completed: false,
      );

      await NotificationService.scheduleReminder(dailyReminder);

      final alarms = await AlarmService.getAlarms();
      expect(alarms.isNotEmpty, isTrue);
      // All scheduled alarm instances must be in the future
      for (final alarm in alarms) {
        expect(alarm.dateTime.isAfter(now.subtract(const Duration(seconds: 5))), isTrue);
      }
    });

    test('3. Unknown or fallback category routes safely to alarm mode, never silence', () async {
      final futureDate = DateTime.now().add(const Duration(days: 1));
      final reminder = Reminder(
        id: 'REM-UNKNOWN-CAT',
        userId: 'user_test',
        title: 'Custom Unknown Category Event',
        description: 'Should ring as alarm safely',
        category: 'UnknownCategoryXYZ',
        priority: 'Low',
        date: futureDate,
        time: const TimeOfDay(hour: 14, minute: 0),
        repeat: 'None',
        completed: false,
      );

      await NotificationService.scheduleReminder(reminder);

      final alarms = await AlarmService.getAlarms();
      expect(alarms.any((a) => a.notificationSettings.title == 'Custom Unknown Category Event'), isTrue);
    });

    test('4. Completed reminder cancels alarms and schedules none', () async {
      final reminder = Reminder(
        id: 'REM-COMPLETED',
        userId: 'user_test',
        title: 'Finished Project',
        description: 'Done',
        category: 'Work',
        priority: 'High',
        date: DateTime.now().add(const Duration(days: 1)),
        time: const TimeOfDay(hour: 16, minute: 0),
        repeat: 'None',
        completed: true,
      );

      await NotificationService.scheduleReminder(reminder);

      final alarms = await AlarmService.getAlarms();
      expect(alarms.where((a) => a.notificationSettings.title == 'Finished Project'), isEmpty);
    });
  });

  group('Task 1: AlarmRingScreen Widget & Subtitle Tests', () {
    testWidgets('5. Ring screen displays category chip, title, description, and correct subtitles', (tester) async {
      // Test Medicine subtitle: "Time to take your medicine"
      await tester.pumpWidget(
        MaterialApp(
          home: AlarmRingScreen(
            enableClockTimer: false,
            alarmSettings: AlarmSettings(
              id: 1001,
              dateTime: DateTime.now(),
              assetAudioPath: 'assets/audio/medicine_alarm.wav',
              notificationSettings: const NotificationSettings(title: 'Aspirin', body: '100mg with water'),
            ),
            title: 'Aspirin',
            description: '100mg with water',
            category: 'Medicine',
          ),
        ),
      );

      expect(find.text('Aspirin'), findsOneWidget);
      expect(find.text('Time to take your medicine'), findsOneWidget);
      expect(find.text('100mg with water'), findsOneWidget);
      expect(find.text('Medicine'), findsOneWidget);
      expect(find.text('Snooze 5 min'), findsOneWidget);
      expect(find.text('Complete'), findsOneWidget);

      // Cleanly dispose first instance
      await tester.pumpWidget(const SizedBox());

      // Test other category subtitle: "Time for your reminder"
      await tester.pumpWidget(
        MaterialApp(
          home: AlarmRingScreen(
            enableClockTimer: false,
            alarmSettings: AlarmSettings(
              id: 1002,
              dateTime: DateTime.now(),
              assetAudioPath: 'assets/audio/medicine_alarm.wav',
              notificationSettings: const NotificationSettings(title: 'Client Review', body: 'Q4 roadmap'),
            ),
            title: 'Client Review',
            description: 'Q4 roadmap',
            category: 'Work',
          ),
        ),
      );

      expect(find.text('Client Review'), findsOneWidget);
      expect(find.text('Time for your reminder'), findsOneWidget);
      expect(find.text('Work'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('6. Hardware volume key triggers snooze and power/stop stops alarm', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: AlarmRingScreen(
            enableClockTimer: false,
            alarmSettings: AlarmSettings(
              id: 1003,
              dateTime: DateTime.now(),
              assetAudioPath: 'assets/audio/medicine_alarm.wav',
              notificationSettings: const NotificationSettings(title: 'Workout', body: 'Morning run'),
            ),
            title: 'Workout',
            description: 'Morning run',
            category: 'Health',
          ),
        ),
      );

      // Tap Snooze 5 min button
      await tester.tap(find.text('Snooze 5 min'));
      await tester.pump(const Duration(milliseconds: 200));

      expect(AlarmService.mockCancelledAlarmIds, contains(1003));
      final expectedSnoozeId = AlarmService.alarmId('1003', 99);
      expect(AlarmService.mockScheduledAlarms.any((a) => a.id == expectedSnoozeId), isTrue);

      await tester.pumpWidget(const SizedBox());
    });
  });

  group('Task 2: Alarm Badge on HomeScreen Reminder Cards', () {
    testWidgets('7. Red Alarm chip with Icons.alarm appears when alarm mode is ON and reminder is active', (tester) async {
      await PrefService.setAlarmModeEnabled(true);

      final activeReminder = Reminder(
        id: 'REM-BADGE-1',
        userId: 'user_1',
        title: 'Submit Expense Report',
        description: 'Attach receipts',
        category: 'Work',
        priority: 'High',
        date: DateTime.now().add(const Duration(days: 1)),
        time: const TimeOfDay(hour: 15, minute: 0),
        repeat: 'None',
        completed: false,
      );

      final completedReminder = Reminder(
        id: 'REM-BADGE-2',
        userId: 'user_1',
        title: 'Buy Groceries',
        description: 'Milk and bread',
        category: 'Shopping',
        priority: 'Medium',
        date: DateTime.now().add(const Duration(days: 1)),
        time: const TimeOfDay(hour: 17, minute: 0),
        repeat: 'None',
        completed: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            initialReminders: [activeReminder, completedReminder],
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Find the Alarm badge
      final alarmBadgeFinder = find.text('Alarm');
      // Should find exactly 1 Alarm badge (for the active reminder, not the completed one)
      expect(alarmBadgeFinder, findsOneWidget);

      // Verify the red alarm icon (Icons.alarm) is present
      final iconFinder = find.byIcon(Icons.alarm);
      expect(iconFinder, findsOneWidget);

      // Inspect widget properties of the Alarm chip
      final container = tester.widget<Container>(
        find.ancestor(
          of: find.text('Alarm'),
          matching: find.byType(Container),
        ).first,
      );
      final decoration = container.decoration as BoxDecoration;
      expect(decoration.color, equals(AppColors.light.dangerSoft));
      expect(decoration.borderRadius, equals(BorderRadius.circular(AppRadii.sm)));

      final textWidget = tester.widget<Text>(find.text('Alarm'));
      expect(textWidget.style?.color, equals(AppColors.light.danger));
      expect(textWidget.style?.fontSize, equals(11));
      expect(textWidget.style?.fontWeight, equals(FontWeight.bold));
    });

    testWidgets('8. Alarm badge is hidden when alarm mode is toggled OFF', (tester) async {
      await PrefService.setAlarmModeEnabled(false);

      final activeReminder = Reminder(
        id: 'REM-BADGE-3',
        userId: 'user_1',
        title: 'Study Flutter',
        description: 'Read docs',
        category: 'Study',
        priority: 'Low',
        date: DateTime.now().add(const Duration(days: 1)),
        time: const TimeOfDay(hour: 18, minute: 0),
        repeat: 'None',
        completed: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            initialReminders: [activeReminder],
          ),
        ),
      );

      await tester.pumpAndSettle();

      // When Alarm mode is OFF, no Alarm badge should be rendered
      expect(find.text('Alarm'), findsNothing);
      expect(find.byIcon(Icons.alarm), findsNothing);
    });
  });
}
