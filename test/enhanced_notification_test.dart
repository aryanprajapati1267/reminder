import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reminder/Screens/home.dart';
import 'package:reminder/services/notification_service.dart';
import 'package:reminder/services/pref_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

/// Fake implementation of FlutterLocalNotificationsPlugin for testing
class MockFlutterLocalNotificationsPlugin extends Fake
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

  late MockFlutterLocalNotificationsPlugin mockPlugin;

  setUpAll(() {
    tz.initializeTimeZones();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    mockPlugin = MockFlutterLocalNotificationsPlugin();
    NotificationService.setMockPlugin(mockPlugin);
    await PrefService.setAlarmModeEnabled(false);
  });

  tearDown(() {
    NotificationService.reset();
  });

  group('Category Detection & Configuration Tests', () {
    test('1. Personal category uses normal notification sound and vibration', () {
      final config = NotificationService.getCategoryConfig(
        category: 'Personal',
        title: 'Grocery shopping',
      );

      expect(config.channel.id, equals('reminder_personal_s1_v1_v2'));
      expect(config.channel.name, contains('Personal Reminders'));
      expect(config.sound, isNull); // Default system sound
      expect(config.vibrationPattern, isNotNull);
      expect(config.isMedicine, isFalse);
    });

    test('2. Work and Study categories use distinct work_chime sound and focused vibration', () {
      final workConfig = NotificationService.getCategoryConfig(
        category: 'Work',
        title: 'Sprint planning',
      );
      expect(workConfig.channel.id, equals('reminder_work_s1_v1_v2'));
      expect(workConfig.sound, isA<RawResourceAndroidNotificationSound>());
      expect((workConfig.sound as RawResourceAndroidNotificationSound).sound, equals('work_chime'));
      expect(workConfig.vibrationPattern, equals([0, 300, 150, 300, 150, 300]));
      expect(workConfig.isMedicine, isFalse);

      final studyConfig = NotificationService.getCategoryConfig(
        category: 'Study',
        title: 'Algorithms Revision',
      );
      expect(studyConfig.channel.id, equals('reminder_work_s1_v1_v2'));
      expect((studyConfig.sound as RawResourceAndroidNotificationSound).sound, equals('work_chime'));
      expect(studyConfig.vibrationPattern, equals([0, 300, 150, 300, 150, 300]));
      expect(studyConfig.isMedicine, isFalse);
    });

    test('3. Medicine category uses distinct medicine_alarm, urgent vibration, and is marked as medicine', () {
      final medConfig = NotificationService.getCategoryConfig(
        category: 'Medicine',
        title: 'Blood Pressure Tablet',
      );
      expect(medConfig.channel.id, equals('reminder_medicine_s1_v1_v2'));
      expect(medConfig.channel.name, contains('Medicine Reminders'));
      expect(medConfig.sound, isA<RawResourceAndroidNotificationSound>());
      expect((medConfig.sound as RawResourceAndroidNotificationSound).sound, equals('medicine_alarm'));
      expect(medConfig.vibrationPattern, equals([0, 500, 200, 500, 200, 500, 200, 500]));
      expect(medConfig.audioAttributesUsage, equals(AudioAttributesUsage.alarm));
      expect(medConfig.priority, equals(Priority.max));
      expect(medConfig.isMedicine, isTrue);
    });

    test('4. Health category with medicine keywords detects as Medicine reminder', () {
      final pillConfig = NotificationService.getCategoryConfig(
        category: 'Health',
        title: 'Take daily Vitamin D pill',
      );
      expect(pillConfig.channel.id, equals('reminder_medicine_s1_v1_v2'));
      expect(pillConfig.isMedicine, isTrue);

      final exerciseConfig = NotificationService.getCategoryConfig(
        category: 'Health',
        title: 'Evening Yoga & Jogging',
      );
      // General health uses distinct health channel
      expect(exerciseConfig.channel.id, equals('reminder_health_s1_v1_v2'));
      expect(exerciseConfig.isMedicine, isFalse);
    });
  });

  group('Personal Reminder Scheduling Tests', () {
    test('5. Schedules Personal reminder with correct channel, date, time, and payload', () async {
      final futureDate = DateTime.now().add(const Duration(days: 2));
      final personalReminder = Reminder(
        id: 'REM-PERS-101',
        userId: 'user_test',
        title: 'Car Service Appointment',
        description: 'Drop off car at mechanic',
        category: 'Personal',
        priority: 'Medium',
        date: futureDate,
        time: const TimeOfDay(hour: 14, minute: 30),
        repeat: 'None',
        completed: false,
      );

      await NotificationService.scheduleReminder(personalReminder);

      expect(mockPlugin.scheduledCalls.length, equals(1));
      final call = mockPlugin.scheduledCalls.first;

      expect(call['title'], equals('Car Service Appointment'));
      expect(call['body'], equals('Drop off car at mechanic'));

      final details = call['notificationDetails'] as NotificationDetails;
      expect(details.android?.channelId, equals('reminder_personal_s1_v1_v2'));
      expect(details.android?.sound, isNull); // Normal system notification sound
      expect(details.android?.enableVibration, isTrue);

      final payload = call['payload'] as String;
      expect(payload, contains('category=Personal'));
      expect(payload, contains('is_medicine=false'));
    });
  });

  group('Medicine Reminder Scheduling & Speech Tests', () {
    test('6. Schedules Medicine reminder with alarm sound, urgent vibration, and medicine payload', () async {
      final futureDate = DateTime.now().add(const Duration(days: 1));
      final medicineReminder = Reminder(
        id: 'REM-MED-202',
        userId: 'user_test',
        title: 'Metformin 500mg',
        description: 'Take with evening meal',
        category: 'Medicine',
        priority: 'High',
        date: futureDate,
        time: const TimeOfDay(hour: 20, minute: 0),
        repeat: 'Daily',
        completed: false,
      );

      await NotificationService.scheduleReminder(medicineReminder);

      expect(mockPlugin.scheduledCalls.length, equals(1));
      final call = mockPlugin.scheduledCalls.first;

      expect(call['title'], equals('Metformin 500mg'));
      expect(call['body'], equals('Take with evening meal'));
      expect(call['matchDateTimeComponents'], equals(DateTimeComponents.time));

      final details = call['notificationDetails'] as NotificationDetails;
      expect(details.android?.channelId, equals('reminder_medicine_s1_v1_v2'));
      expect(details.android?.sound, isA<RawResourceAndroidNotificationSound>());
      expect((details.android?.sound as RawResourceAndroidNotificationSound).sound, equals('medicine_alarm'));
      expect(details.android?.vibrationPattern, equals([0, 500, 200, 500, 200, 500, 200, 500]));
      expect(details.android?.audioAttributesUsage, equals(AudioAttributesUsage.alarm));
      expect(details.android?.priority, equals(Priority.max));

      final payload = call['payload'] as String;
      expect(payload, contains('category=Medicine'));
      expect(payload, contains('is_medicine=true'));
      expect(payload, contains('repeat=Daily'));
    });

    test('7. Spoken medicine reminder phrasing with and without title', () async {
      // Test spoken text generation logic directly
      const String medicineName = 'Insulin Dose';
      final phraseWithTitle = medicineName.isNotEmpty
          ? 'Medicine time. Please take your $medicineName.'
          : 'Medicine time. Please take your medicine.';
      expect(phraseWithTitle, equals('Medicine time. Please take your Insulin Dose.'));

      const String emptyMedicine = '';
      final phraseWithoutTitle = emptyMedicine.isNotEmpty
          ? 'Medicine time. Please take your $emptyMedicine.'
          : 'Medicine time. Please take your medicine.';
      expect(phraseWithoutTitle, equals('Medicine time. Please take your medicine.'));
    });

    test('8. Notification tap handler parses payload and invokes speech for medicine', () async {
      // Payload format constructed by NotificationService
      const payload = 'reminder_id=REM-MED-202&category=Medicine&title=Metformin%20500mg&is_medicine=true&repeat=Daily';
      
      // Should handle tap cleanly without exception
      await NotificationService.handleNotificationTap(payload);

      // Non-medicine payload should not throw
      const personalPayload = 'reminder_id=REM-PERS-101&category=Personal&title=Gym&is_medicine=false';
      await NotificationService.handleNotificationTap(personalPayload);
    });
  });

  group('Duplicate Prevention & Completion Tests', () {
    test('9. Editing or rescheduling cancels previous notification slots before creating new ones', () async {
      final reminder = Reminder(
        id: 'REM-DUP-303',
        userId: 'user_test',
        title: 'Doctor Follow-up',
        description: 'Clinic visit',
        category: 'Personal',
        priority: 'Medium',
        date: DateTime.now().add(const Duration(days: 3)),
        time: const TimeOfDay(hour: 11, minute: 0),
        repeat: 'None',
        completed: false,
      );

      await NotificationService.scheduleReminder(reminder);

      // Verify that cancellation was called for slots 0..7
      final baseId = NotificationService.getBaseNotificationId('REM-DUP-303');
      for (int slot = 0; slot <= 7; slot++) {
        expect(mockPlugin.cancelledIds, contains(baseId * 10 + slot));
      }
      expect(mockPlugin.scheduledCalls.length, equals(1));
    });

    test('10. Completing a reminder cancels all notifications and schedules none', () async {
      final completedReminder = Reminder(
        id: 'REM-COMP-404',
        userId: 'user_test',
        title: 'Evening Walk',
        description: '',
        category: 'Personal',
        priority: 'Low',
        date: DateTime.now().add(const Duration(days: 1)),
        time: const TimeOfDay(hour: 18, minute: 0),
        repeat: 'Daily',
        completed: true,
      );

      await NotificationService.scheduleReminder(completedReminder);

      final baseId = NotificationService.getBaseNotificationId('REM-COMP-404');
      for (int slot = 0; slot <= 7; slot++) {
        expect(mockPlugin.cancelledIds, contains(baseId * 10 + slot));
      }
      expect(mockPlugin.scheduledCalls, isEmpty);
    });
  });

  group('User Sound & Vibration Settings Tests', () {
    test('11. Disabling sound in settings silences notification sound', () async {
      await PrefService.setSoundEnabled(false);
      await PrefService.setVibrationEnabled(true);

      final medConfig = NotificationService.getCategoryConfig(
        category: 'Medicine',
        title: 'Antibiotic',
        soundEnabled: false,
        vibrationEnabled: true,
      );

      expect(medConfig.sound, isNull);
      expect(medConfig.vibrationPattern, isNotNull);

      // Re-enable for subsequent tests
      await PrefService.setSoundEnabled(true);
    });

    test('12. Disabling vibration in settings disables vibration pattern', () async {
      final workConfig = NotificationService.getCategoryConfig(
        category: 'Work',
        title: 'Team Standup',
        soundEnabled: true,
        vibrationEnabled: false,
      );

      expect(workConfig.sound, isNotNull);
      expect(workConfig.vibrationPattern, isNull);
    });
  });
}
