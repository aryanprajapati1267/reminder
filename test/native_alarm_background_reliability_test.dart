import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reminder/Screens/alarm_ring_screen.dart';
import 'package:reminder/Screens/home.dart';
import 'package:reminder/main.dart' show navigatorKey;
import 'package:reminder/services/alarm_service.dart';
import 'package:reminder/services/notification_service.dart';
import 'package:reminder/services/pref_service.dart';
import 'package:reminder/theme/app_theme.dart';
import 'package:reminder/utils/shared_pref_util.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class _SpyNotificationsPlugin extends Fake
    implements FlutterLocalNotificationsPlugin {
  final List<Map<String, dynamic>> zonedCalls = [];
  final List<int> cancelledIds = [];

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
    zonedCalls.add({
      'id': id,
      'title': title,
      'scheduledDate': scheduledDate,
      'androidScheduleMode': androidScheduleMode,
      'androidDetails': notificationDetails.android,
    });
  }

  @override
  Future<void> cancel(int id, {String? tag}) async {
    cancelledIds.add(id);
  }

  @override
  Future<void> cancelAll() async {}

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async =>
      const [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const nativeChannel = MethodChannel('com.example.reminder/native_alarm');
  const alarmControlChannel = MethodChannel('com.example.reminder/alarm_control');

  final List<MethodCall> nativeCalls = [];
  final Map<int, Map<String, dynamic>> fakeNativeAlarms = {};
  int? fakeRingingId;
  bool fakeFullScreenAllowed = true;

  setUpAll(() {
    tz.initializeTimeZones();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(alarmControlChannel, (call) async => true);
  });

  setUp(() async {
    nativeCalls.clear();
    fakeNativeAlarms.clear();
    fakeRingingId = null;
    fakeFullScreenAllowed = true;

    SharedPreferences.setMockInitialValues({
      'isLoggedIn': true,
      'userId': 'native_test_user',
      'userName': 'Test User',
      'userEmail': 'test@example.com',
    });
    await SharedPrefUtil.init();
    AlarmService.resetMock();
    PrefService.setMockHandler((_) async => {'success': true, 'reminders': []});

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(nativeChannel, (MethodCall call) async {
      nativeCalls.add(call);
      switch (call.method) {
        case 'scheduleAlarm':
          final map = Map<String, dynamic>.from(call.arguments as Map);
          final id = (map['id'] as num).toInt();
          fakeNativeAlarms[id] = map;
          return true;
        case 'stopAlarm':
          final args = call.arguments as Map?;
          final id = (args?['alarmId'] as num?)?.toInt();
          if (id != null) {
            fakeNativeAlarms.remove(id);
            if (fakeRingingId == id) fakeRingingId = null;
          }
          return true;
        case 'stopAll':
          fakeNativeAlarms.clear();
          fakeRingingId = null;
          return true;
        case 'isRinging':
          final args = call.arguments as Map?;
          final id = (args?['alarmId'] as num?)?.toInt();
          return id != null ? fakeRingingId == id : fakeRingingId != null;
        case 'getAlarms':
          return fakeNativeAlarms.values.toList();
        case 'getRingingAlarm':
          return fakeRingingId != null ? fakeNativeAlarms[fakeRingingId] : null;
        case 'canUseFullScreenIntent':
          return fakeFullScreenAllowed;
        case 'openFullScreenIntentSettings':
          return true;
      }
      return null;
    });
  });

  tearDown(() {
    PrefService.setMockHandler(null);
    AlarmService.resetMock();
    NotificationService.reset();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(nativeChannel, null);
  });

  group('Native Android AlarmClock & Screen-Off/Background Reliability', () {
    test('schedules exact millisecond timestamp and respects soundEnabled + vibrationEnabled toggles',
        () async {
      AlarmService.debugForceNativeAndroid = true;
      NotificationService.setMockPlugin(_SpyNotificationsPlugin());
      await AlarmService.initialize();

      await PrefService.setNotificationsEnabled(true);
      await PrefService.setAlarmModeEnabled(true);
      await PrefService.setSoundEnabled(false);
      await PrefService.setVibrationEnabled(true);

      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final rem = Reminder(
        id: 'rem_exact_1',
        userId: 'native_test_user',
        title: 'Take Iron Tablet',
        description: 'With water',
        category: 'Medicine',
        priority: 'High',
        date: DateTime(tomorrow.year, tomorrow.month, tomorrow.day),
        time: const TimeOfDay(hour: 9, minute: 30),
        repeat: 'None',
        completed: false,
      );

      await AlarmService.scheduleReminderAlarm(rem);

      final scheduleCalls =
          nativeCalls.where((c) => c.method == 'scheduleAlarm').toList();
      expect(scheduleCalls.length, 1);

      final args = Map<String, dynamic>.from(scheduleCalls.single.arguments as Map);
      final expectedMillis =
          DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9, 30)
              .millisecondsSinceEpoch;
      expect(args['id'], AlarmService.alarmId('rem_exact_1', 0));
      expect(args['triggerAtMillis'], expectedMillis);
      expect(args['soundEnabled'], isFalse);
      expect(args['volume'], 0.0);
      expect(args['vibrate'], isTrue);
      expect(args['snoozeAlarmId'], AlarmService.alarmId('rem_exact_1', 99));
    });

    test('snooze cancels active alarm and schedules native AlarmClock 5 min ahead',
        () async {
      AlarmService.debugForceNativeAndroid = true;
      NotificationService.setMockPlugin(_SpyNotificationsPlugin());
      await AlarmService.initialize();

      await PrefService.setSoundEnabled(true);
      await PrefService.setVibrationEnabled(false);

      final ringId = AlarmService.alarmId('rem_snooze_native', 0);
      fakeNativeAlarms[ringId] = {
        'id': ringId,
        'triggerAtMillis': DateTime.now().millisecondsSinceEpoch,
        'title': 'Check Pressure',
        'body': 'Scheduled reminder alert',
        'category': 'Health',
        'reminderId': 'rem_snooze_native',
      };
      await AlarmService.saveAlarmMetadata(ringId, {
        'reminderId': 'rem_snooze_native',
        'title': 'Check Pressure',
        'description': 'Scheduled reminder alert',
        'category': 'Health',
        'occurrence': DateTime(2026, 12, 9, 10, 0).toIso8601String(),
      });

      final before = DateTime.now();
      final ok = await AlarmService.snooze(
        ringId,
        5,
        reminderId: 'rem_snooze_native',
        title: '',
      );
      final after = DateTime.now();

      expect(ok, isTrue);
      expect(fakeNativeAlarms.containsKey(ringId), isFalse);

      final snoozeId = AlarmService.alarmId('rem_snooze_native', 99);
      expect(fakeNativeAlarms.containsKey(snoozeId), isTrue);
      final snoozeMap = fakeNativeAlarms[snoozeId]!;
      expect(snoozeMap['isSnooze'], isTrue);
      expect(snoozeMap['soundEnabled'], isTrue);
      expect(snoozeMap['vibrate'], isFalse);
      expect(snoozeMap['title'], '[Snoozed 5 min] Check Pressure');

      final scheduledAt =
          DateTime.fromMillisecondsSinceEpoch((snoozeMap['triggerAtMillis'] as num).toInt());
      expect(
        scheduledAt.isAfter(before.add(const Duration(minutes: 4, seconds: 58))),
        isTrue,
      );
      expect(
        scheduledAt.isBefore(after.add(const Duration(minutes: 5, seconds: 5))),
        isTrue,
      );
    });

    test('pruneOrphanedAlarms cancels deleted/stale reminder alarms while sparing ringing and active ones',
        () async {
      AlarmService.enableMockMode();
      NotificationService.setMockPlugin(_SpyNotificationsPlugin());
      await SharedPrefUtil.setString('userId', 'USER_PRUNE');
      await PrefService.setNotificationsEnabled(true);
      await PrefService.setAlarmModeEnabled(true);

      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final deletedId = 'rem_deleted_orphan';
      final ringingDeletedId = 'rem_deleted_ringing_now';
      final activeId = 'rem_active_keep';

      final orphanSlot0 = AlarmService.alarmId(deletedId, 0);
      final ringingSlot0 = AlarmService.alarmId(ringingDeletedId, 0);
      final activeSlot0 = AlarmService.alarmId(activeId, 0);

      AlarmService.mockScheduledAlarms.addAll([
        AlarmSettings(
          id: orphanSlot0,
          dateTime: tomorrow,
          assetAudioPath: 'assets/audio/medicine_alarm.wav',
          notificationSettings: const NotificationSettings(title: 'Orphan', body: ''),
        ),
        AlarmSettings(
          id: ringingSlot0,
          dateTime: tomorrow,
          assetAudioPath: 'assets/audio/medicine_alarm.wav',
          notificationSettings: const NotificationSettings(title: 'Ringing', body: ''),
        ),
        AlarmSettings(
          id: activeSlot0,
          dateTime: tomorrow.add(const Duration(hours: 1)),
          assetAudioPath: 'assets/audio/medicine_alarm.wav',
          notificationSettings: const NotificationSettings(title: 'Keep', body: ''),
        ),
      ]);
      AlarmService.mockRingingAlarmIds.add(ringingSlot0);

      await AlarmService.saveAlarmMetadata(orphanSlot0, {'reminderId': deletedId});
      await AlarmService.saveAlarmMetadata(ringingSlot0, {'reminderId': ringingDeletedId});
      await AlarmService.saveAlarmMetadata(activeSlot0, {'reminderId': activeId});

      await AlarmService.pruneOrphanedAlarms({activeId});

      expect(AlarmService.mockScheduledAlarms.any((a) => a.id == orphanSlot0), isFalse);
      expect(AlarmService.mockCancelledAlarmIds, contains(orphanSlot0));
      expect(AlarmService.mockScheduledAlarms.any((a) => a.id == ringingSlot0), isTrue);
      expect(AlarmService.mockScheduledAlarms.any((a) => a.id == activeSlot0), isTrue);
      expect(await AlarmService.getAlarmMetadata(orphanSlot0), isEmpty);
    });

    test('non-alarm notifications schedule with AndroidScheduleMode.alarmClock and public lockscreen visibility',
        () async {
      AlarmService.enableMockMode();
      final spy = _SpyNotificationsPlugin();
      NotificationService.setMockPlugin(spy);

      await PrefService.setNotificationsEnabled(true);
      await PrefService.setAlarmModeEnabled(false);

      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final rem = Reminder(
        id: 'rem_notif_clock',
        userId: 'native_test_user',
        title: 'Standup Meeting',
        description: 'Room 2',
        category: 'Work',
        priority: 'High',
        date: DateTime(tomorrow.year, tomorrow.month, tomorrow.day),
        time: const TimeOfDay(hour: 11, minute: 15),
        repeat: 'None',
        completed: false,
      );

      await NotificationService.scheduleReminder(rem);

      expect(spy.zonedCalls.length, 1);
      final call = spy.zonedCalls.single;
      expect(call['androidScheduleMode'], AndroidScheduleMode.alarmClock);
      final details = call['androidDetails'] as AndroidNotificationDetails;
      expect(details.visibility, NotificationVisibility.public);
      expect(details.category, AndroidNotificationCategory.alarm);
    });

    test('getDebugNotificationStatus includes fullScreenAllowed from native alarm channel',
        () async {
      AlarmService.debugForceNativeAndroid = true;
      NotificationService.setMockPlugin(_SpyNotificationsPlugin());
      fakeFullScreenAllowed = false;

      final status = await NotificationService.getDebugNotificationStatus();
      expect(status['fullScreenAllowed'], isFalse);

      fakeFullScreenAllowed = true;
      final status2 = await NotificationService.getDebugNotificationStatus();
      expect(status2['fullScreenAllowed'], isTrue);
    });

    testWidgets('native onAlarmRang opens AlarmRingScreen and onAlarmStopped closes it',
        (tester) async {
      AlarmService.debugForceNativeAndroid = true;
      NotificationService.setMockPlugin(_SpyNotificationsPlugin());

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const Scaffold(body: Center(child: Text('HomeHost'))),
        ),
      );
      await AlarmService.initialize();
      await tester.pump();

      final alarmId = AlarmService.alarmId('rem_bg_ring', 0);
      final rangCall = MethodCall('onAlarmRang', {
        'id': alarmId,
        'triggerAtMillis': DateTime(2026, 12, 9, 10, 30).millisecondsSinceEpoch,
        'title': 'Take Vitamin D',
        'body': 'After breakfast',
        'category': 'Medicine',
        'reminderId': 'rem_bg_ring',
        'occurrence': DateTime(2026, 12, 9, 10, 30).toIso8601String(),
        'repeat': 'None',
        'assetAudioPath': 'assets/audio/medicine_alarm.wav',
        'soundEnabled': true,
        'vibrate': true,
        'loopAudio': true,
        'volume': 1.0,
        'isSnooze': false,
      });

      final codec = const StandardMethodCodec();
      await tester.runAsync(() async {
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
          nativeChannel.name,
          codec.encodeMethodCall(rangCall),
          (_) {},
        );
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(AlarmRingScreen), findsOneWidget);
      expect(find.text('Take Vitamin D'), findsOneWidget);

      final stopCall = MethodCall('onAlarmStopped', {
        'alarmId': alarmId,
        'reminderId': 'rem_bg_ring',
      });
      await tester.runAsync(() async {
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
          nativeChannel.name,
          codec.encodeMethodCall(stopCall),
          (_) {},
        );
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();

      expect(find.byType(AlarmRingScreen), findsNothing);
      expect(AlarmService.isRingScreenShowing, isFalse);
    });
  });
}
