import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reminder/Screens/home.dart';
import 'package:reminder/services/alarm_service.dart';
import 'package:reminder/services/history_service.dart';
import 'package:reminder/services/pref_service.dart';
import 'package:reminder/utils/shared_pref_util.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefUtil.init();
    AlarmService.enableMockMode();
  });

  tearDown(() {
    AlarmService.resetMock();
  });

  group('AlarmService.upcomingOccurrences Unit Tests', () {
    // 1. Daily with time already passed today
    test('Daily with time already passed today starts tomorrow for 14 occurrences', () {
      final now = DateTime(2026, 11, 4, 10, 30); // 10:30 AM
      final reminder = Reminder(
        id: 'daily_passed',
        title: 'Morning Daily Meds',
        description: 'Take medicine',
        category: 'Medicine',
        priority: 'High',
        date: DateTime(2026, 11, 1), // Started earlier
        time: const TimeOfDay(hour: 9, minute: 0), // 09:00 AM (already passed today)
        repeat: 'Daily',
      );

      final occurrences = AlarmService.upcomingOccurrences(reminder, now: now);

      expect(occurrences.length, 14);
      // First occurrence should be tomorrow Nov 5 at 09:00
      expect(occurrences.first, DateTime(2026, 11, 5, 9, 0));
      // Last occurrence should be Nov 18 at 09:00 (14 days: 5,6,7,8,9,10,11,12,13,14,15,16,17,18)
      expect(occurrences.last, DateTime(2026, 11, 18, 9, 0));
      for (int i = 0; i < occurrences.length; i++) {
        expect(occurrences[i].isAfter(now), isTrue);
      }
    });

    // 2. Daily with a future start date
    test('Daily with a future start date does not ring before that date', () {
      final now = DateTime(2026, 11, 4, 8, 0); // Today is Nov 4
      final reminder = Reminder(
        id: 'daily_future',
        title: 'Future Daily Task',
        description: 'Start in a few days',
        category: 'Work',
        priority: 'Medium',
        date: DateTime(2026, 11, 10), // Starts Nov 10
        time: const TimeOfDay(hour: 9, minute: 0),
        repeat: 'Daily',
      );

      final occurrences = AlarmService.upcomingOccurrences(reminder, now: now);

      expect(occurrences.length, 14);
      // First occurrence should be on the start date Nov 10 at 09:00
      expect(occurrences.first, DateTime(2026, 11, 10, 9, 0));
      // No occurrence should be before Nov 10
      for (final occ in occurrences) {
        expect(occ.isBefore(DateTime(2026, 11, 10, 9, 0)), isFalse);
      }
    });

    // 3. Weekly
    test('Weekly schedules next 8 occurrences on the same weekday 7 days apart', () {
      final now = DateTime(2026, 11, 4, 12, 0); // Wednesday Nov 4, 2026
      // Reminder starts on Friday Nov 6, 2026 at 15:00
      final reminder = Reminder(
        id: 'weekly_rem',
        title: 'Weekly Sync',
        description: 'Team meeting',
        category: 'Work',
        priority: 'High',
        date: DateTime(2026, 11, 6), // Friday (weekday 5)
        time: const TimeOfDay(hour: 15, minute: 0),
        repeat: 'Weekly',
      );

      final occurrences = AlarmService.upcomingOccurrences(reminder, now: now);

      expect(occurrences.length, 8);
      // First is Friday Nov 6
      expect(occurrences.first, DateTime(2026, 11, 6, 15, 0));
      for (int i = 0; i < occurrences.length; i++) {
        expect(occurrences[i].weekday, DateTime.friday);
        if (i > 0) {
          // Exactly 7 calendar days apart
          expect(occurrences[i].difference(occurrences[i - 1]).inDays, 7);
        }
      }
    });

    // 4. Custom with 3 days
    test('Custom repeat with 3 days produces occurrences over the next 28 days', () {
      // Nov 4, 2026 is Wednesday
      final now = DateTime(2026, 11, 4, 8, 0);
      final reminder = Reminder(
        id: 'custom_3',
        title: 'Gym Workout',
        description: 'Mon, Wed, Fri',
        category: 'Health',
        priority: 'Medium',
        date: DateTime(2026, 11, 1),
        time: const TimeOfDay(hour: 18, minute: 0), // 6:00 PM (ahead today)
        repeat: 'Custom: Mon, Wed, Fri',
      );

      final occurrences = AlarmService.upcomingOccurrences(reminder, now: now);

      // 4 weeks of Mon, Wed, Fri = 12 occurrences
      expect(occurrences.length, 12);
      for (final occ in occurrences) {
        expect([DateTime.monday, DateTime.wednesday, DateTime.friday].contains(occ.weekday), isTrue);
        expect(occ.isBefore(now), isFalse);
      }
    });

    // 5. Custom with all 7 days
    test('Custom repeat with all 7 days produces 28 occurrences across 28 days', () {
      final now = DateTime(2026, 11, 4, 8, 0);
      final reminder = Reminder(
        id: 'custom_all7',
        title: 'Hydration',
        description: 'Daily habit',
        category: 'Health',
        priority: 'Low',
        date: DateTime(2026, 11, 1),
        time: const TimeOfDay(hour: 12, minute: 0),
        repeat: 'Custom: Mon, Tue, Wed, Thu, Fri, Sat, Sun',
      );

      final occurrences = AlarmService.upcomingOccurrences(reminder, now: now);

      expect(occurrences.length, 28);
      for (int i = 0; i < occurrences.length; i++) {
        expect(occurrences[i].isBefore(now), isFalse);
      }
    });

    // 6. Custom with unparseable string
    test('Custom repeat with unparseable string logs warning and returns empty list', () {
      final now = DateTime(2026, 11, 4, 8, 0);
      final reminder = Reminder(
        id: 'custom_invalid',
        title: 'Invalid Repeat',
        description: 'Invalid',
        category: 'Personal',
        priority: 'Low',
        date: DateTime(2026, 11, 1),
        time: const TimeOfDay(hour: 12, minute: 0),
        repeat: 'Custom: UnknownX, FooBar',
      );

      final occurrences = AlarmService.upcomingOccurrences(reminder, now: now);

      expect(occurrences, isEmpty);
    });

    // 7. Monthly on 31st across Feb, 30-day months, and across a year end
    test('Monthly on 31st clamps across February, 30-day months, and crosses year end', () {
      // Start reference: Oct 15, 2026. Target day: 31st.
      final now = DateTime(2026, 10, 15, 10, 0);
      final reminder = Reminder(
        id: 'monthly_31',
        title: 'End of Month Review',
        description: 'Review finances',
        category: 'Personal',
        priority: 'High',
        date: DateTime(2026, 10, 31),
        time: const TimeOfDay(hour: 17, minute: 0),
        repeat: 'Monthly',
      );

      final occurrences = AlarmService.upcomingOccurrences(reminder, now: now);

      expect(occurrences.length, 6);
      // 1. Oct 2026: 31st (31 days)
      expect(occurrences[0], DateTime(2026, 10, 31, 17, 0));
      // 2. Nov 2026: clamped to 30th (30 days)
      expect(occurrences[1], DateTime(2026, 11, 30, 17, 0));
      // 3. Dec 2026: back to 31st (31 days)
      expect(occurrences[2], DateTime(2026, 12, 31, 17, 0));
      // 4. Jan 2027: year end crossed! 31st (31 days)
      expect(occurrences[3], DateTime(2027, 1, 31, 17, 0));
      // 5. Feb 2027: clamped to 28th (non-leap year)
      expect(occurrences[4], DateTime(2027, 2, 28, 17, 0));
      // 6. Mar 2027: back to 31st (31 days)
      expect(occurrences[5], DateTime(2027, 3, 31, 17, 0));
    });

    // 8. None in the past
    test('One-time reminder in the past returns empty list', () {
      final now = DateTime(2026, 11, 4, 12, 0);
      final reminder = Reminder(
        id: 'none_past',
        title: 'Past Task',
        description: 'Already happened',
        category: 'Personal',
        priority: 'Low',
        date: DateTime(2026, 11, 1),
        time: const TimeOfDay(hour: 10, minute: 0),
        repeat: 'None',
      );

      final occurrences = AlarmService.upcomingOccurrences(reminder, now: now);

      expect(occurrences, isEmpty);
    });
  });

  group('Alarm ID Scheme, Snooze Stability and Cancel Tests', () {
    // 9. Slot IDs unique and inside int32 range
    test('Slot IDs are unique across slots 0..89 and slot 99, and always fit int32', () {
      const reminderId = 'test_reminder_abc123';
      const int maxInt32 = 2147483647;
      final Set<int> ids = {};

      for (int slot = 0; slot <= 89; slot++) {
        final id = AlarmService.alarmId(reminderId, slot);
        expect(id, greaterThanOrEqualTo(0));
        expect(id, lessThanOrEqualTo(maxInt32));
        expect(ids.contains(id), isFalse);
        ids.add(id);
      }

      final snoozeId = AlarmService.alarmId(reminderId, 99);
      expect(snoozeId, greaterThanOrEqualTo(0));
      expect(snoozeId, lessThanOrEqualTo(maxInt32));
      expect(ids.contains(snoozeId), isFalse);
    });

    // 10. Snooze ID stable across repeated snoozes
    test('Snooze ID is stable across repeated snoozes', () async {
      const reminderId = 'stable_snooze_rem';
      final snoozeId1 = AlarmService.alarmId(reminderId, 99);

      // Simulate first snooze
      await AlarmService.snooze(
        snoozeId1,
        5,
        reminderId: reminderId,
        title: 'Test Reminder',
      );
      final alarmsAfterFirst = await AlarmService.getAlarms();
      expect(alarmsAfterFirst.any((a) => a.id == snoozeId1), isTrue);

      // Simulate snoozing again on the same reminder
      final snoozeId2 = AlarmService.alarmId(reminderId, 99);
      expect(snoozeId1, equals(snoozeId2));

      await AlarmService.snooze(
        snoozeId2,
        5,
        reminderId: reminderId,
        title: 'Test Reminder',
      );
      final alarmsAfterSecond = await AlarmService.getAlarms();
      // Should replace, not duplicate
      final matching = alarmsAfterSecond.where((a) => a.id == snoozeId2).toList();
      expect(matching.length, 1);
    });

    // 11. cancelScheduledOccurrences keeps slot 99
    test('cancelScheduledOccurrences cancels slots 0..89 but keeps slot 99', () async {
      const reminderId = 'cancel_test_rem';
      final reminder = Reminder(
        id: reminderId,
        title: 'Daily Medication',
        description: 'Take pill',
        category: 'Medicine',
        priority: 'High',
        date: DateTime(2026, 11, 4),
        time: const TimeOfDay(hour: 20, minute: 0),
        repeat: 'Daily',
      );

      // Schedule alarms
      await AlarmService.scheduleReminderAlarm(reminder);
      // Also schedule a snooze alarm (slot 99)
      final snoozeId = AlarmService.alarmId(reminderId, 99);
      await AlarmService.snooze(
        AlarmService.alarmId(reminderId, 0),
        5,
        reminderId: reminderId,
        title: 'Daily Medication',
      );

      var alarms = await AlarmService.getAlarms();
      expect(alarms.any((a) => a.id == snoozeId), isTrue);
      expect(alarms.any((a) => a.id == AlarmService.alarmId(reminderId, 1)), isTrue);

      // Call cancelScheduledOccurrences
      await AlarmService.cancelScheduledOccurrences(reminderId);

      alarms = await AlarmService.getAlarms();
      // Slot 99 must STILL BE PRESENT
      expect(alarms.any((a) => a.id == snoozeId), isTrue);
      // Scheduled slots 0..89 must be gone
      expect(alarms.any((a) => a.id >= AlarmService.alarmId(reminderId, 0) && a.id <= AlarmService.alarmId(reminderId, 89)), isFalse);
    });

    // 12. cancelAllForReminder removes slot 99
    test('cancelAllForReminder removes slots 0..89 AND slot 99', () async {
      const reminderId = 'cancel_all_test_rem';
      final reminder = Reminder(
        id: reminderId,
        title: 'One-time Task',
        description: 'Complete task',
        category: 'Personal',
        priority: 'Medium',
        date: DateTime(2026, 11, 10),
        time: const TimeOfDay(hour: 10, minute: 0),
        repeat: 'None',
      );

      await AlarmService.scheduleReminderAlarm(reminder);
      final snoozeId = AlarmService.alarmId(reminderId, 99);
      await AlarmService.snooze(
        AlarmService.alarmId(reminderId, 0),
        5,
        reminderId: reminderId,
        title: 'One-time Task',
      );

      var alarms = await AlarmService.getAlarms();
      expect(alarms.any((a) => a.id == snoozeId), isTrue);

      // Call cancelAllForReminder
      await AlarmService.cancelAllForReminder(reminderId);

      alarms = await AlarmService.getAlarms();
      // All alarms including snooze must be removed
      expect(alarms.any((a) => a.id == snoozeId), isFalse);
      expect(alarms.any((a) => a.id >= AlarmService.alarmId(reminderId, 0) && a.id <= AlarmService.alarmId(reminderId, 99)), isFalse);
    });

    // 13. Slot assignment skips ringing IDs and never overwrites ringing occurrence metadata
    test('scheduleReminderAlarm skips ringing slot IDs and preserves ringing occurrence metadata', () async {
      await PrefService.setNotificationsEnabled(true);
      await PrefService.setAlarmModeEnabled(true);

      const reminderId = 'ring_skip_daily';
      final reminder = Reminder(
        id: reminderId,
        title: 'Morning Meds',
        description: 'Take with water',
        category: 'Medicine',
        priority: 'High',
        date: DateTime(2026, 11, 1),
        time: const TimeOfDay(hour: 9, minute: 0),
        repeat: 'Daily',
      );

      final ringingSlot0Id = AlarmService.alarmId(reminderId, 0);
      final originalTodayOcc = '2026-12-07T09:00:00.000';
      await AlarmService.saveAlarmMetadata(ringingSlot0Id, {
        'reminderId': reminderId,
        'title': 'Morning Meds',
        'category': 'Medicine',
        'repeatSlot': 0,
        'occurrence': originalTodayOcc,
      });

      // Mark slot 0 as currently ringing (also present in scheduled alarms list as in real plugin)
      AlarmService.mockRingingAlarmIds.add(ringingSlot0Id);
      final futureSlot1Before = DateTime(2026, 12, 8, 9, 0);

      await AlarmService.scheduleReminderAlarm(reminder);

      // Ringing ID must still have untouched occurrence metadata (not overwritten)
      final metaAfter = await AlarmService.getAlarmMetadata(ringingSlot0Id);
      expect(metaAfter['occurrence'], equals(originalTodayOcc));

      // None of the newly scheduled future alarms may reuse ringingSlot0Id
      final scheduled = await AlarmService.getAlarms();
      final scheduledSlot1 = AlarmService.alarmId(reminderId, 1);
      expect(scheduled.any((a) => a.id == ringingSlot0Id), isFalse);
      expect(scheduled.any((a) => a.id == scheduledSlot1 && a.dateTime.year == futureSlot1Before.year), isTrue);
      // All 14 future occurrences are still scheduled (slots 1..14)
      final futureAlarmsForReminder = scheduled
          .where((a) => a.id >= AlarmService.alarmId(reminderId, 1) && a.id <= AlarmService.alarmId(reminderId, 89))
          .toList();
      expect(futureAlarmsForReminder.length, greaterThanOrEqualTo(13));
    });

    // 14. Two reminders in the same minute both keep their alarms (later shifted +1 min)
    test('scheduleReminderAlarm shifts later reminder by +1 min on same-minute collision', () async {
      await PrefService.setNotificationsEnabled(true);
      await PrefService.setAlarmModeEnabled(true);

      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final remA = Reminder(
        id: 'same_min_a',
        title: 'Pill A',
        description: 'First pill',
        category: 'Medicine',
        priority: 'High',
        date: DateTime(tomorrow.year, tomorrow.month, tomorrow.day),
        time: const TimeOfDay(hour: 14, minute: 30),
        repeat: 'None',
      );
      final remB = Reminder(
        id: 'same_min_b',
        title: 'Pill B',
        description: 'Second pill',
        category: 'Medicine',
        priority: 'High',
        date: DateTime(tomorrow.year, tomorrow.month, tomorrow.day),
        time: const TimeOfDay(hour: 14, minute: 30),
        repeat: 'None',
      );

      await AlarmService.scheduleReminderAlarm(remA);
      await AlarmService.scheduleReminderAlarm(remB);

      final alarms = await AlarmService.getAlarms();
      final alarmA = alarms.firstWhere((a) => a.id == AlarmService.alarmId('same_min_a', 0));
      final alarmB = alarms.firstWhere((a) => a.id == AlarmService.alarmId('same_min_b', 0));

      expect(alarmA.dateTime, equals(DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 14, 30)));
      expect(alarmB.dateTime, equals(DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 14, 31)));

      // Logical occurrence metadata for B keeps the reminder's true occurrence minute (14:30)
      final metaB = await AlarmService.getAlarmMetadata(alarmB.id);
      expect(
        metaB['occurrence'],
        equals(DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 14, 30).toIso8601String()),
      );
    });

    // 15. Snooze preserves original occurrence in metadata and completeReminder uses occurrenceAt
    test('Snooze stores original occurrence and completeReminder records occurrenceAt day in history and done set', () async {
      await SharedPrefUtil.setString('userId', 'USER_OCC_TEST');
      await HistoryService.instance.loadHistory(userId: 'USER_OCC_TEST');
      PrefService.setMockHandler((payload) async => {'success': true});

      const remId = 'rem_snooze_occ';
      final slot0Id = AlarmService.alarmId(remId, 0);
      const origOccIso = '2026-12-06T23:55:00.000';
      await AlarmService.saveAlarmMetadata(slot0Id, {
        'reminderId': remId,
        'title': 'Night Meds',
        'category': 'Medicine',
        'occurrence': origOccIso,
      });

      await AlarmService.snooze(
        slot0Id,
        5,
        reminderId: remId,
        title: 'Night Meds',
        category: 'Medicine',
      );

      final snoozeId = AlarmService.alarmId(remId, 99);
      final snoozeMeta = await AlarmService.getAlarmMetadata(snoozeId);
      expect(snoozeMeta['occurrence'], equals(origOccIso));

      final daily = Reminder(
        id: remId,
        userId: 'USER_OCC_TEST',
        title: 'Night Meds',
        description: 'Every night',
        category: 'Medicine',
        priority: 'High',
        date: DateTime(2026, 12, 1),
        time: const TimeOfDay(hour: 23, minute: 55),
        repeat: 'Daily',
      );

      await HomeScreen.completeReminder(
        remId,
        reminder: daily,
        occurrenceAt: DateTime.parse(origOccIso),
      );

      expect(daily.completed, isFalse);
      final doneSet = await HomeScreen.getDoneOccurrences(remId);
      expect(doneSet, contains('2026-12-06'));
      expect(HistoryService.instance.items.any((h) => h.reminderId == remId && h.scheduledAt == origOccIso), isTrue);

      PrefService.setMockHandler(null);
    });

    // 16. Re-snooze does not stack [Snoozed 5 min] prefixes and preserves both colliding alarms
    test('Re-snooze cleans duplicate prefix and shifts +1 min when another alarm occupies the snooze minute', () async {
      final now = DateTime.now();
      final otherTime = now.add(const Duration(minutes: 5));
      final otherAlarmId = AlarmService.alarmId('other_collision_rem', 0);

      AlarmService.mockScheduledAlarms.add(
        AlarmSettings(
          id: otherAlarmId,
          dateTime: otherTime,
          assetAudioPath: 'assets/audio/medicine_alarm.wav',
          notificationSettings: const NotificationSettings(
            title: 'Existing Alarm',
            body: 'Keep intact',
          ),
        ),
      );

      const remId = 'rem_resnooze_clean';
      final snoozeId = AlarmService.alarmId(remId, 99);
      final ok = await AlarmService.snooze(
        snoozeId,
        5,
        reminderId: remId,
        title: '[Snoozed 5 min] [Snoozed 5 min] Evening Pills',
        category: 'Medicine',
      );

      expect(ok, isTrue);
      final alarms = await AlarmService.getAlarms();
      expect(alarms.any((a) => a.id == otherAlarmId), isTrue);
      final snoozeAlarm = alarms.firstWhere((a) => a.id == snoozeId);
      expect(snoozeAlarm.notificationSettings.title, equals('[Snoozed 5 min] Evening Pills'));
      // Shifted +1 minute to avoid colliding with otherTime
      expect(snoozeAlarm.dateTime.minute, isNot(equals(otherTime.minute)));
    });
  });
}

