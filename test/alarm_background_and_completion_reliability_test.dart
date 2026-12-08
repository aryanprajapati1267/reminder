import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reminder/Screens/alarm_ring_screen.dart';
import 'package:reminder/Screens/home.dart';
import 'package:reminder/Screens/splash.dart';
import 'package:reminder/services/alarm_service.dart';
import 'package:reminder/services/history_service.dart';
import 'package:reminder/services/notification_service.dart';
import 'package:reminder/services/pref_service.dart';
import 'package:reminder/theme/app_theme.dart';
import 'package:reminder/utils/shared_pref_util.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;

class _FakeNotificationsPlugin extends Fake implements FlutterLocalNotificationsPlugin {
  final List<int> cancelledIds = [];

  @override
  Future<void> cancel(int id, {String? tag}) async {
    cancelledIds.add(id);
  }

  @override
  Future<void> cancelAll() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefUtil.init();
    AlarmService.enableMockMode();
  });

  tearDown(() {
    AlarmService.resetMock();
    PrefService.setMockHandler(null);
  });

  group('A1: AlarmSettings builder options', () {
    test('scheduleReminderAlarm creates settings with warningNotificationOnKill = false', () async {
      await SharedPrefUtil.setString('userId', 'USER_A1');
      await PrefService.setNotificationsEnabled(true);
      await PrefService.setAlarmModeEnabled(true);

      final reminder = Reminder(
        id: 'test_a1',
        userId: 'USER_A1',
        title: 'A1 Test Reminder',
        description: 'Test description',
        category: 'Personal',
        priority: 'High',
        date: DateTime.now().add(const Duration(days: 1)),
        time: const TimeOfDay(hour: 10, minute: 0),
        repeat: 'None',
      );

      await AlarmService.scheduleReminderAlarm(reminder);
      expect(AlarmService.mockScheduledAlarms.isNotEmpty, isTrue);
      final alarm = AlarmService.mockScheduledAlarms.first;
      expect(alarm.warningNotificationOnKill, isFalse);
      expect(alarm.notificationSettings.stopButton, 'Stop');
    });

    test('snooze creates settings with warningNotificationOnKill = false and stopButton Stop', () async {
      await AlarmService.snooze(
        12345,
        5,
        reminderId: 'rem_snooze_a1',
        title: 'Snooze Meds',
        description: 'Take with food',
        category: 'Medicine',
      );

      expect(AlarmService.mockScheduledAlarms.isNotEmpty, isTrue);
      final snoozeAlarm = AlarmService.mockScheduledAlarms.firstWhere(
        (a) => a.id == AlarmService.alarmId('rem_snooze_a1', 99),
      );
      expect(snoozeAlarm.warningNotificationOnKill, isFalse);
      expect(snoozeAlarm.notificationSettings.stopButton, 'Stop');
      expect(snoozeAlarm.notificationSettings.title, '[Snoozed 5 min] Snooze Meds');
    });
  });

  group('B4 & B3: Self-contained Pending Queue & Multi-user isolation', () {
    test('addPendingCompletion saves self-contained record with full payload and userId', () async {
      await SharedPrefUtil.setString('userId', 'USER_123');

      final payload = {
        'id': 'rem_999',
        'userId': 'USER_123',
        'title': 'Detailed Doctor Visit',
        'fullTitle': 'Detailed Doctor Visit',
        'description': 'Bring lab reports',
        'category': 'Health',
        'priority': 'High',
        'date': '2026-11-10',
        'time': '10:30 AM',
        'repeat': 'None',
        'completed': true,
        'status': 'Completed',
      };

      await PrefService.addPendingCompletion('rem_999', payload: payload, userId: 'USER_123');

      final pending = await PrefService.getPendingCompletions();
      expect(pending.length, 1);
      final item = pending.first;
      expect(item['reminderId'], 'rem_999');
      expect(item['userId'], 'USER_123');
      expect(item['completedAt'], isNotNull);
      expect(item['payload'], isNotNull);
      expect(item['payload']['title'], 'Detailed Doctor Visit');
      expect(item['payload']['completed'], isTrue);
      expect(item['payload']['status'], 'Completed');
    });

    test('syncPendingCompletions sends stored full payload and removes on success', () async {
      await SharedPrefUtil.setString('userId', 'USER_SYNC_1');

      Map<String, dynamic>? receivedPayload;
      PrefService.setMockHandler((payload) async {
        receivedPayload = payload;
        return {'success': true};
      });

      final storedPayload = {
        'id': 'rem_sync_1',
        'userId': 'USER_SYNC_1',
        'title': 'Workout Session',
        'fullTitle': 'Workout Session',
        'description': 'Leg day',
        'category': 'Personal',
        'priority': 'Medium',
        'date': '2026-11-05',
        'time': '07:00 AM',
        'repeat': 'None',
        'completed': true,
        'status': 'Completed',
      };

      await PrefService.addPendingCompletion('rem_sync_1', payload: storedPayload, userId: 'USER_SYNC_1');
      expect(await PrefService.isPendingCompletion('rem_sync_1'), isTrue);

      await PrefService.syncPendingCompletions();

      expect(receivedPayload, isNotNull);
      expect(receivedPayload!['action'], 'updateReminder');
      expect(receivedPayload!['title'], 'Workout Session');
      expect(receivedPayload!['completed'], isTrue);
      expect(receivedPayload!['status'], 'Completed');
      expect(await PrefService.isPendingCompletion('rem_sync_1'), isFalse);
    });

    test('Multi-user isolation: sync skips records whose userId differs from logged-in user', () async {
      // User A creates a pending completion
      await SharedPrefUtil.setString('userId', 'USER_A');
      await PrefService.addPendingCompletion('rem_user_a', payload: {
        'id': 'rem_user_a',
        'userId': 'USER_A',
        'title': 'User A Secret Task',
        'completed': true,
        'status': 'Completed',
      }, userId: 'USER_A');

      // Now User B logs in
      await SharedPrefUtil.setString('userId', 'USER_B');

      int syncCalls = 0;
      PrefService.setMockHandler((payload) async {
        syncCalls++;
        return {'success': true};
      });

      // Sync runs while User B is logged in
      await PrefService.syncPendingCompletions();

      // User A's record was not synced for User B
      expect(syncCalls, 0);
      // It remains in the queue
      final pending = await PrefService.getPendingCompletions();
      expect(pending.any((item) => item['reminderId'] == 'rem_user_a'), isTrue);
    });

    test('Legacy records without userId are treated as current user and synced once', () async {
      await SharedPrefUtil.setString('userId', 'USER_LEGACY');

      final prefs = await SharedPreferences.getInstance();
      // Write old record without userId or payload
      await prefs.setString(
        'pending_completed_reminders',
        '[{"reminderId": "rem_old_format", "completedAt": "2026-11-04T00:00:00Z"}]',
      );

      // Save dummy cached reminder so legacy lookup finds it
      await PrefService.saveCachedRemindersRaw('USER_LEGACY', [
        {
          'id': 'rem_old_format',
          'userId': 'USER_LEGACY',
          'title': 'Old Cached Reminder',
          'completed': false,
        }
      ]);

      Map<String, dynamic>? sentPayload;
      PrefService.setMockHandler((payload) async {
        sentPayload = payload;
        return {'success': true};
      });

      await PrefService.syncPendingCompletions();

      expect(sentPayload, isNotNull);
      expect(sentPayload!['id'], 'rem_old_format');
      expect(sentPayload!['userId'], 'USER_LEGACY');
      expect(sentPayload!['completed'], isTrue);
      expect(await PrefService.isPendingCompletion('rem_old_format'), isFalse);
    });

    test('logout tries sync and clears pending completion queue', () async {
      await SharedPrefUtil.setString('userId', 'USER_LOGOUT');
      await PrefService.addPendingCompletion('rem_logout', payload: {
        'id': 'rem_logout',
        'userId': 'USER_LOGOUT',
        'title': 'Pre logout task',
        'completed': true,
      }, userId: 'USER_LOGOUT');

      expect(await PrefService.isPendingCompletion('rem_logout'), isTrue);

      PrefService.setMockHandler((payload) async {
        return {'success': true};
      });

      await PrefService.logout();

      final pendingAfter = await PrefService.getPendingCompletions();
      expect(pendingAfter.isEmpty, isTrue);
    });
  });

  group('B7: History deduplication by reminderId + occurrence time', () {
    test('recordCompleted updates existing entry for same occurrence instead of duplicating', () async {
      await SharedPrefUtil.setString('userId', 'USER_HIST');

      // First record for Nov 5 09:00 occurrence
      await HistoryService.instance.recordCompleted(
        reminderId: 'rep_daily_1',
        userId: 'USER_HIST',
        title: 'Daily Vitamin C',
        repeat: 'Daily',
        scheduledAt: '2026-11-05T09:00:00.000',
      );

      expect(HistoryService.instance.items.length, 1);

      // Re-recording the exact same occurrence (e.g. idempotent retry)
      await HistoryService.instance.recordCompleted(
        reminderId: 'rep_daily_1',
        userId: 'USER_HIST',
        title: 'Daily Vitamin C (updated description)',
        description: 'With a glass of water',
        repeat: 'Daily',
        scheduledAt: '2026-11-05T09:00:00.000',
      );

      // Must still be exactly 1 entry in history (deduplicated)
      expect(HistoryService.instance.items.length, 1);
      expect(HistoryService.instance.items.first.description, 'With a glass of water');

      // A different occurrence date (Nov 6 09:00) should create a second entry
      await HistoryService.instance.recordCompleted(
        reminderId: 'rep_daily_1',
        userId: 'USER_HIST',
        title: 'Daily Vitamin C',
        repeat: 'Daily',
        scheduledAt: '2026-11-06T09:00:00.000',
      );

      expect(HistoryService.instance.items.length, 2);
    });
  });

  group('B2 & B6: Local phase & WakeLock coordination', () {
    test('completeReminder invokes onInitialBackendFinished when backend attempt completes', () async {
      await SharedPrefUtil.setString('userId', 'USER_WL');

      PrefService.setMockHandler((payload) async {
        return {'success': true};
      });

      final reminder = Reminder(
        id: 'rem_wl_test',
        userId: 'USER_WL',
        title: 'Test Wake Lock',
        description: 'Ensure lock released after backend attempt',
        category: 'Personal',
        priority: 'Medium',
        date: DateTime.now().add(const Duration(days: 1)),
        time: const TimeOfDay(hour: 15, minute: 30),
        repeat: 'None',
      );

      bool wakeLockReleased = false;

      await HomeScreen.completeReminder(
        'rem_wl_test',
        reminder: reminder,
        onInitialBackendFinished: () {
          wakeLockReleased = true;
        },
      );

      // Local phase is completed immediately
      expect(reminder.completed, isTrue);

      // Wait a tick for the async unawaited backend handler
      await Future.delayed(const Duration(milliseconds: 100));

      expect(wakeLockReleased, isTrue);
    });
  });

  group('Reliability Follow-ups: Pending Skip, Dispose Top-Up, Done Card, Splash & Theme Pickers', () {
    test('Pending completion skips scheduling across scheduleReminderAlarm, scheduleReminder, rescheduleReminderById, rescheduleAllActiveReminders', () async {
      tz.initializeTimeZones();
      NotificationService.setMockPlugin(_FakeNotificationsPlugin());
      await SharedPrefUtil.setString('userId', 'USER_PEND');
      await PrefService.setNotificationsEnabled(true);
      await PrefService.setAlarmModeEnabled(true);

      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final pendingRem = Reminder(
        id: 'pending_non_repeat_1',
        userId: 'USER_PEND',
        title: 'One Time Done',
        description: 'Pending sync',
        category: 'Personal',
        priority: 'Medium',
        date: DateTime(tomorrow.year, tomorrow.month, tomorrow.day),
        time: const TimeOfDay(hour: 11, minute: 0),
        repeat: 'None',
        completed: false,
      );
      final activeRem = Reminder(
        id: 'active_non_repeat_2',
        userId: 'USER_PEND',
        title: 'Still Active',
        description: 'Must arm',
        category: 'Work',
        priority: 'High',
        date: DateTime(tomorrow.year, tomorrow.month, tomorrow.day),
        time: const TimeOfDay(hour: 15, minute: 0),
        repeat: 'None',
        completed: false,
      );

      await PrefService.saveCachedRemindersRaw('USER_PEND', [
        pendingRem.toMap(),
        activeRem.toMap(),
      ]);
      await PrefService.addPendingCompletion(
        pendingRem.id!,
        payload: pendingRem.toMap(),
        userId: 'USER_PEND',
      );
      PrefService.setMockHandler((payload) async {
        if (payload['action'] == 'getReminders') {
          return {
            'success': true,
            'reminders': [
              pendingRem.toMap()..['completed'] = false,
              activeRem.toMap()..['completed'] = false,
            ],
          };
        }
        return {'success': true};
      });

      await AlarmService.scheduleReminderAlarm(pendingRem);
      expect(AlarmService.mockScheduledAlarms.any((a) => a.id == AlarmService.alarmId(pendingRem.id!, 0)), isFalse);

      await NotificationService.scheduleReminder(pendingRem);
      expect(AlarmService.mockScheduledAlarms.any((a) => a.id == AlarmService.alarmId(pendingRem.id!, 0)), isFalse);

      await NotificationService.rescheduleReminderById(pendingRem.id!);
      expect(AlarmService.mockScheduledAlarms.any((a) => a.id == AlarmService.alarmId(pendingRem.id!, 0)), isFalse);

      await NotificationService.rescheduleAllActiveReminders();
      expect(AlarmService.mockScheduledAlarms.any((a) => a.id == AlarmService.alarmId(pendingRem.id!, 0)), isFalse);
      expect(AlarmService.mockScheduledAlarms.any((a) => a.id == AlarmService.alarmId(activeRem.id!, 0)), isTrue);

      NotificationService.reset();
    });

    testWidgets('AlarmRingScreen dispose triggers top-up once when dismissed without Complete or Snooze', (tester) async {
      tz.initializeTimeZones();
      NotificationService.setMockPlugin(_FakeNotificationsPlugin());
      await SharedPrefUtil.setString('userId', 'USER_DISPOSE');
      await PrefService.setNotificationsEnabled(true);
      await PrefService.setAlarmModeEnabled(true);

      final dailyRem = Reminder(
        id: 'rem_dispose_topup',
        userId: 'USER_DISPOSE',
        title: 'Dispose Topup Med',
        description: 'Daily dose',
        category: 'Medicine',
        priority: 'High',
        date: DateTime(2026, 12, 1),
        time: const TimeOfDay(hour: 21, minute: 0),
        repeat: 'Daily',
        completed: false,
      );
      await PrefService.saveCachedRemindersRaw('USER_DISPOSE', [dailyRem.toMap()]);

      await tester.pumpWidget(
        MaterialApp(
          home: AlarmRingScreen(
            enableClockTimer: false,
            alarmSettings: AlarmSettings(
              id: AlarmService.alarmId('rem_dispose_topup', 0),
              dateTime: DateTime.now(),
              assetAudioPath: 'assets/audio/medicine_alarm.wav',
              notificationSettings: const NotificationSettings(
                title: 'Dispose Topup Med',
                body: 'Daily dose',
                stopButton: 'Stop',
              ),
            ),
            title: 'Dispose Topup Med',
            description: 'Daily dose',
            category: 'Medicine',
            reminderId: 'rem_dispose_topup',
          ),
        ),
      );

      expect(AlarmService.mockScheduledAlarms, isEmpty);

      // Dispose ring screen without Complete/Snooze
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();

      expect(
        AlarmService.mockScheduledAlarms.any(
          (a) => a.id >= AlarmService.alarmId('rem_dispose_topup', 0) &&
              a.id <= AlarmService.alarmId('rem_dispose_topup', 89),
        ),
        isTrue,
      );

      NotificationService.reset();
    });

    testWidgets('Repeating reminder card shows checked when selected date is in done occurrences without marking reminder completed', (tester) async {
      tz.initializeTimeZones();
      NotificationService.setMockPlugin(_FakeNotificationsPlugin());
      await SharedPrefUtil.setString('userId', 'USER_CARD');
      PrefService.setMockHandler((payload) async => {'success': false});

      final now = DateTime.now();
      final todayKey = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      final daily = Reminder(
        id: 'rep_card_done',
        userId: 'USER_CARD',
        title: 'Daily Walk',
        description: '30 mins',
        category: 'Health',
        priority: 'Medium',
        date: now,
        time: const TimeOfDay(hour: 22, minute: 0),
        repeat: 'Daily',
        completed: false,
      );

      await HomeScreen.markOccurrenceDone('rep_card_done', todayKey);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: HomeScreen(initialReminders: [daily]),
        ),
      );
      await tester.pumpAndSettle();

      // Card check circle shows Icons.check on TODAY while r.completed remains false
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(daily.completed, isFalse);

      NotificationService.reset();
    });

    testWidgets('SplashScreen waits at least 800 ms, shows new loader + caption, and animates icon from center in 300 ms', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: SplashScreen(),
        ),
      );

      // Verify new loader specs and caption
      final indicator = tester.widget<CircularProgressIndicator>(find.byType(CircularProgressIndicator));
      expect(indicator.strokeWidth, 3.5);
      expect(indicator.backgroundColor, AppColors.light.primarySoft);
      expect(indicator.strokeCap, StrokeCap.round);
      expect(find.text('Getting your reminders ready'), findsOneWidget);

      // At t=0: icon starts at exact vertical center (logical height 1200 -> 600.0)
      final rectAtStart = tester.getRect(find.byIcon(Icons.notifications_rounded).first);
      final centerAtStart = rectAtStart.center.dy;
      expect(centerAtStart, closeTo(600.0, 2.0));

      // At t=350ms: animation completed (moved up), but still < 800ms minimum so still on SplashScreen
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(SplashScreen), findsOneWidget);
      final centerAtEnd = tester.getRect(find.byIcon(Icons.notifications_rounded).first).center.dy;
      expect(centerAtEnd, lessThan(centerAtStart));

      // After >= 800ms: navigates away
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.byType(SplashScreen), findsNothing);
    });

    testWidgets('Date and time pickers use current theme surface color in dark mode instead of Colors.white', (tester) async {
      tz.initializeTimeZones();
      NotificationService.setMockPlugin(_FakeNotificationsPlugin());
      await SharedPrefUtil.setString('userId', 'USER_PICKER');
      PrefService.setMockHandler((payload) async => {'success': false});

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: ThemeMode.dark,
          home: const HomeScreen(initialReminders: []),
        ),
      );
      await tester.pumpAndSettle();

      // Open Add Reminder modal sheet via FAB
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      // Open Date picker
      await tester.tap(find.widgetWithText(TextField, 'Date'));
      await tester.pumpAndSettle();
      final dateCtx = tester.element(find.byType(DatePickerDialog));
      expect(Theme.of(dateCtx).colorScheme.surface, equals(AppColors.dark.surface));
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();

      // Open Time picker
      await tester.tap(find.widgetWithText(TextField, 'Time'));
      await tester.pumpAndSettle();
      final timeCtx = tester.element(find.byType(TimePickerDialog));
      expect(Theme.of(timeCtx).colorScheme.surface, equals(AppColors.dark.surface));

      NotificationService.reset();
    });
  });
}
