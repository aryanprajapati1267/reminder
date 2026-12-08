// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reminder/services/pref_service.dart';
import 'package:reminder/utils/shared_pref_util.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefUtil.init();
  });

  test('Test signup, addReminder, updateReminder, deleteReminder, and getReminders', () async {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final testEmail = 'user_$timestamp@test.com';
    print('1. Registering user $testEmail...');
    final signupRes = await PrefService.registerUserApi(
      name: 'Test Runner',
      email: testEmail,
      password: 'Password123!',
    );
    expect(signupRes['success'], isTrue);
    final userId = signupRes['user']?['id']?.toString() ?? '';
    expect(userId, isNotEmpty);
    print('Got userId: $userId');

    // 2. Add Reminder
    print('2. Adding reminder...');
    final addRes = await PrefService.addReminderApi(reminder: {
      'userId': userId,
      'title': 'Original Task $timestamp',
      'description': 'Original description',
      'category': 'Work',
      'priority': 'High',
      'date': '2026-10-21',
      'time': '10:00 AM',
      'repeat': 'None',
      'completed': false,
    });
    expect(addRes['success'], isTrue);
    final reminderId = addRes['reminder']?['id']?.toString() ?? '';
    expect(reminderId, isNotEmpty);
    print('Added reminder: $reminderId');

    // 3. Test getRemindersApi and verify speed & userId isolation
    print('3. Calling getRemindersApi...');
    final sw = Stopwatch()..start();
    final reminders = await PrefService.getRemindersApi(userId: userId);
    print('getRemindersApi returned ${reminders.length} items in ${sw.elapsedMilliseconds}ms');
    expect(reminders, isNotEmpty);
    expect(reminders.any((r) => r.id == reminderId), isTrue);
    for (final r in reminders) {
      expect(r.userId, equals(userId));
    }

    // 4. Test concurrent in-flight deduplication
    print('4. Testing concurrent in-flight deduplication...');
    final future1 = PrefService.getRemindersApi(userId: userId);
    final future2 = PrefService.getRemindersApi(userId: userId);
    final results = await Future.wait([future1, future2]);
    expect(results[0].length, equals(results[1].length));

    // 5. Update Reminder
    print('5. Updating reminder...');
    final updateRes = await PrefService.updateReminderApi(reminder: {
      'id': reminderId,
      'userId': userId,
      'title': 'Updated Task $timestamp',
      'description': 'Updated description',
      'category': 'Personal',
      'priority': 'Low',
      'date': '2026-10-22',
      'time': '11:00 AM',
      'repeat': 'Daily',
      'completed': true,
    });
    expect(updateRes['success'], isTrue);

    // 6. Verify updated reminder returned by getRemindersApi
    final afterUpdate = await PrefService.getRemindersApi(userId: userId);
    final updated = afterUpdate.firstWhere((r) => r.id == reminderId);
    expect(updated.title, equals('Updated Task $timestamp'));
    expect(updated.completed, isTrue);

    // 7. Delete Reminder
    print('7. Deleting reminder...');
    final delRes = await PrefService.deleteReminderApi(id: reminderId, userId: userId);
    expect(delRes['success'], isTrue);

    // 8. Verify deleted reminder is no longer returned
    final afterDelete = await PrefService.getRemindersApi(userId: userId);
    expect(afterDelete.any((r) => r.id == reminderId), isFalse);
    print('All API flow tests passed successfully!');
  }, timeout: const Timeout(Duration(minutes: 3)), skip: 'Production live test - skipped to protect production Google Sheets data');
}
