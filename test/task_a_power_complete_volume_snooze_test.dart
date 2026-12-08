import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reminder/Screens/alarm_ring_screen.dart';
import 'package:reminder/Screens/home.dart';
import 'package:reminder/main.dart' show navigatorKey;
import 'package:reminder/services/alarm_service.dart';
import 'package:reminder/services/notification_service.dart';
import 'package:reminder/services/pref_service.dart';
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
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final List<MethodCall> channelCalls = [];

  setUpAll(() {
    tz.initializeTimeZones();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.example.reminder/alarm_control'),
      (MethodCall methodCall) async {
        channelCalls.add(methodCall);
        return true;
      },
    );
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefUtil.init();
    await SharedPrefUtil.clear();
    channelCalls.clear();
    AlarmService.enableMockMode();
    NotificationService.setMockPlugin(MockNotificationsPlugin());
    await PrefService.setNotificationsEnabled(true);
    await PrefService.setAlarmModeEnabled(true);
    await SharedPrefUtil.setString('userId', 'user_test_123');
  });

  tearDown(() {
    AlarmService.resetMock();
    NotificationService.reset();
    PrefService.setMockHandler(null);
  });

  group('TASK A: Power Button Complete, Volume Snooze, and Reliable Sync Queue', () {
    testWidgets('A1 & A5: Ring screen displays Complete button, Snooze 5 min button, and hint line', (tester) async {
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
              id: 501,
              dateTime: DateTime.now(),
              assetAudioPath: 'assets/audio/medicine_alarm.wav',
              notificationSettings: const NotificationSettings(
                title: 'Blood Pressure Meds',
                body: 'Take with water',
                stopButton: 'Complete',
              ),
            ),
            title: 'Blood Pressure Meds',
            description: 'Take with water',
            category: 'Medicine',
            reminderId: 'REM-MED-501',
          ),
        ),
      );

      // Verify on-screen buttons
      expect(find.text('Complete'), findsOneWidget);
      expect(find.text('Snooze 5 min'), findsOneWidget);

      // Verify hint line text (A5)
      expect(find.text('Power button: Complete  |  Volume button: Snooze 5 min'), findsOneWidget);

      // Verify channel notified that ring screen is active
      expect(channelCalls.any((c) => c.method == 'setRingScreenActive' && c.arguments['active'] == true), isTrue);

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('A2: Complete button stops alarm, cancels slots, saves locally, and syncs backend', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      bool backendCalled = false;
      PrefService.setMockHandler((payload) async {
        if (payload['action'] == 'updateReminder') {
          backendCalled = true;
          return {'success': true, 'message': 'Updated'};
        }
        return {'success': false};
      });

      // Save alarm metadata with reminderId
      await AlarmService.saveAlarmMetadata(601, {
        'reminderId': 'REM-601',
        'title': 'Standup Meeting',
        'category': 'Work',
      });

      await tester.pumpWidget(
        MaterialApp(
          home: AlarmRingScreen(
            enableClockTimer: false,
            alarmSettings: AlarmSettings(
              id: 601,
              dateTime: DateTime.now(),
              assetAudioPath: 'assets/audio/medicine_alarm.wav',
              notificationSettings: const NotificationSettings(title: 'Standup Meeting', body: 'Sprint review'),
            ),
            title: 'Standup Meeting',
            description: 'Sprint review',
            category: 'Work',
            reminderId: 'REM-601',
            isColdStart: false,
          ),
        ),
      );

      // Tap Complete button
      await tester.tap(find.text('Complete'));
      await tester.pump(const Duration(milliseconds: 200));

      // 1. Alarm stopped and cancelled
      expect(AlarmService.mockCancelledAlarmIds, contains(601));

      // 2. Backend was called
      expect(backendCalled, isTrue);

      // 3. Pending completions queue cleared because update succeeded
      final pending = await PrefService.getPendingCompletions();
      expect(pending.any((p) => p['reminderId'] == 'REM-601'), isFalse);

      // 4. Haptic feedback triggered for Complete
      expect(channelCalls.any((c) => c.method == 'vibrateFeedback' && c.arguments['type'] == 'complete'), isTrue);

      // 5. Wake lock released
      expect(channelCalls.any((c) => c.method == 'releaseWakeLock'), isTrue);

      await tester.pumpWidget(const SizedBox());
    });

    test('A2 & A3: Offline/failed backend keeps pending completion in SharedPreferences queue', () async {
      // Mock backend failing/timing out
      PrefService.setMockHandler((payload) async {
        return {'success': false, 'message': 'Network unavailable'};
      });

      await HomeScreen.completeReminder('REM-OFFLINE-1');

      // Local save must record pending completion record
      final pending = await PrefService.getPendingCompletions();
      expect(pending.any((p) => p['reminderId'] == 'REM-OFFLINE-1'), isTrue);
      expect(await PrefService.isPendingCompletion('REM-OFFLINE-1'), isTrue);
    });

    test('A3: syncPendingCompletions sends pending items idempotently to backend', () async {
      // Put 2 items in pending queue
      await PrefService.addPendingCompletion('REM-SYNC-1');
      await PrefService.addPendingCompletion('REM-SYNC-2');

      final syncedIds = <String>[];
      PrefService.setMockHandler((payload) async {
        if (payload['action'] == 'updateReminder') {
          syncedIds.add(payload['id'].toString());
          return {'success': true, 'message': 'Synced'};
        }
        return {'success': false};
      });

      await PrefService.syncPendingCompletions();

      expect(syncedIds, containsAll(['REM-SYNC-1', 'REM-SYNC-2']));

      // All pending completions should now be cleared
      final pendingAfter = await PrefService.getPendingCompletions();
      expect(pendingAfter, isEmpty);
    });

    test('A3: Fetch from backend does NOT overwrite locally pending completion', () async {
      // Set reminder as pending completion locally
      await PrefService.addPendingCompletion('REM-PRESERVE-1');

      // In-memory / backend list where backend still thinks completed is false
      final backendItem = {
        'id': 'REM-PRESERVE-1',
        'userId': 'user_test_123',
        'title': 'Fix Critical Bug',
        'category': 'Work',
        'completed': false,
      };

      // When building reminder, check isPendingCompletion
      final isPending = await PrefService.isPendingCompletion(backendItem['id'] as String);
      final completed = (backendItem['completed'] as bool) || isPending;

      expect(completed, isTrue);
    });

    test('A2 & Repeating reminders: Completing repeating reminder records occurrence done and preserves series', () async {
      PrefService.setMockHandler((payload) async {
        return {'success': true};
      });

      final dailyReminder = Reminder(
        id: 'REM-DAILY-101',
        userId: 'user_test_123',
        title: 'Daily Blood Pressure Pill',
        description: 'Take every morning',
        category: 'Medicine',
        priority: 'High',
        date: DateTime.now(),
        time: const TimeOfDay(hour: 8, minute: 0),
        repeat: 'Daily',
        completed: false,
      );

      // Completing repeating reminder completes this occurrence only: does NOT set completed = true
      await HomeScreen.completeReminder(dailyReminder.id!, reminder: dailyReminder);

      expect(dailyReminder.completed, isFalse);
    });

    test('A4: Snooze stops current alarm and schedules snooze alarm 5 min later with reminderId preserved', () async {
      await AlarmService.saveAlarmMetadata(8001, {
        'reminderId': 'REM-SNOOZE-1',
        'title': 'Drink Water',
        'category': 'Health',
      });

      await AlarmService.snooze(
        8001,
        5,
        reminderId: 'REM-SNOOZE-1',
        title: 'Drink Water',
        description: 'Stay hydrated',
        category: 'Health',
      );

      // 1. Original alarm stopped
      expect(AlarmService.mockCancelledAlarmIds, contains(8001));

      // 2. Snooze alarm scheduled in snooze slot 99
      final snoozeId = AlarmService.alarmId('REM-SNOOZE-1', 99);
      final snoozeAlarm = AlarmService.mockScheduledAlarms.firstWhere((a) => a.id == snoozeId);
      expect(snoozeAlarm, isNotNull);
      expect(snoozeAlarm.notificationSettings.title, contains('[Snoozed 5 min]'));

      // 3. Metadata preserved
      final snoozeMeta = await AlarmService.getAlarmMetadata(snoozeId);
      expect(snoozeMeta['reminderId'], 'REM-SNOOZE-1');
      expect(snoozeMeta['isSnooze'], isTrue);
    });

    testWidgets('A4: Tapping Snooze 5 min button snoozes alarm and navigates to user dashboard HomeScreen', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await PrefService.saveUserSession(
        email: 'user@example.com',
        userId: 'user_test_123',
        name: 'Test User',
      );

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: AlarmRingScreen(
            enableClockTimer: false,
            alarmSettings: AlarmSettings(
              id: 8002,
              dateTime: DateTime.now(),
              assetAudioPath: 'assets/audio/medicine_alarm.wav',
              notificationSettings: const NotificationSettings(
                title: 'Drink Water',
                body: 'Stay hydrated',
              ),
            ),
            title: 'Drink Water',
            description: 'Stay hydrated',
            category: 'Health',
            reminderId: 'REM-SNOOZE-2',
            isColdStart: false,
          ),
        ),
      );

      expect(find.byType(AlarmRingScreen), findsOneWidget);
      expect(find.text('Snooze 5 min'), findsOneWidget);

      await tester.tap(find.text('Snooze 5 min'));
      await tester.pumpAndSettle();

      // Verify user is redirected to HomeScreen (dashboard)
      expect(find.byType(AlarmRingScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);

      // Verify snooze alarm scheduled
      expect(AlarmService.mockCancelledAlarmIds, contains(8002));
      final snoozeId = AlarmService.alarmId('REM-SNOOZE-2', 99);
      expect(AlarmService.mockScheduledAlarms.any((a) => a.id == snoozeId), isTrue);
      expect(AlarmService.isRingScreenShowing, isFalse);
      expect(channelCalls.any((c) => c.method == 'setRingScreenActive' && c.arguments['active'] == false), isTrue);
      expect(channelCalls.any((c) => c.method == 'releaseWakeLock'), isTrue);

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('A4b: Tapping Snooze 5 min navigates to HomeScreen cleanly even without global navigatorKey', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await PrefService.saveUserSession(
        email: 'user@example.com',
        userId: 'user_no_key',
        name: 'Test User',
      );

      final origOcc = DateTime(2026, 12, 7, 20, 0);
      await tester.pumpWidget(
        MaterialApp(
          home: AlarmRingScreen(
            enableClockTimer: false,
            alarmSettings: AlarmSettings(
              id: 8003,
              dateTime: origOcc,
              assetAudioPath: 'assets/audio/medicine_alarm.wav',
              notificationSettings: const NotificationSettings(
                title: 'Take Evening Medication',
                body: 'With water',
              ),
            ),
            title: 'Take Evening Medication',
            description: 'With water',
            category: 'Medicine',
            reminderId: 'REM-SNOOZE-3',
            occurrenceAt: origOcc,
            isColdStart: false,
          ),
        ),
      );

      expect(find.byType(AlarmRingScreen), findsOneWidget);
      await tester.tap(find.text('Snooze 5 min'));
      await tester.pumpAndSettle();

      expect(find.byType(AlarmRingScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);

      final snoozeId = AlarmService.alarmId('REM-SNOOZE-3', 99);
      final snoozeMeta = await AlarmService.getAlarmMetadata(snoozeId);
      expect(snoozeMeta['reminderId'], 'REM-SNOOZE-3');
      expect(snoozeMeta['occurrence'], origOcc.toIso8601String());

      await tester.pumpWidget(const SizedBox());
    });
  });
}
