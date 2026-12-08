import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reminder/Screens/home.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Dynamic Google Sheets Reminders Dashboard Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({
        'isLoggedIn': true,
        'userId': 'user_test_1',
        'userName': 'Alex Morgan',
        'userEmail': 'alex.morgan@example.com',
      });
    });

    testWidgets('1. Empty reminders sheet displays empty state and hides cards', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // Empty list of reminders
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await tester.pumpAndSettle();

      // Empty state text & inline Add Reminder CTA
      expect(find.text('No reminders yet'), findsOneWidget);
      expect(find.text('Add Reminder'), findsWidgets);

      // Removed sections should not appear
      expect(find.text('Total Reminders'), findsNothing);
      expect(find.text('Completed Reminders'), findsNothing);
      expect(find.text('See All (5)'), findsNothing);
    });

    testWidgets('2. Reminders belonging to another user are filtered out', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final mixedReminders = [
        Reminder(
          id: '1',
          userId: 'user_test_1',
          title: 'My Task 1',
          description: 'Belongs to logged in user',
          category: 'Work',
          priority: 'High',
          date: DateTime.now(),
          time: const TimeOfDay(hour: 9, minute: 0),
        ),
        Reminder(
          id: '2',
          userId: 'other_user_999',
          title: 'Secret Other Task',
          description: 'Should never appear for user_test_1',
          category: 'Personal',
          priority: 'Low',
          date: DateTime.now(),
          time: const TimeOfDay(hour: 11, minute: 0),
        ),
      ];

      await tester.pumpWidget(MaterialApp(
        home: HomeScreen(initialReminders: mixedReminders),
      ));
      await tester.pumpAndSettle();

      // Logged-in user's task must be present
      expect(find.text('My Task 1'), findsOneWidget);
      // Other user's task must NEVER be displayed
      expect(find.text('Secret Other Task'), findsNothing);
    });

    testWidgets('3. Reminder cards are dynamically displayed with all fields', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final today = DateTime.now();
      final userReminders = [
        Reminder(
          id: '1',
          userId: 'user_test_1',
          title: 'Team Sync',
          description: 'Weekly team meeting',
          category: 'Work',
          priority: 'High',
          date: today,
          time: const TimeOfDay(hour: 10, minute: 0),
          repeat: 'Weekly',
          completed: false,
        ),
        Reminder(
          id: '2',
          userId: 'user_test_1',
          title: 'Study Flutter',
          description: 'Read documentation and widgets',
          category: 'Study',
          priority: 'Medium',
          date: today,
          time: const TimeOfDay(hour: 14, minute: 0),
          repeat: 'Daily',
          completed: true,
        ),
      ];

      await tester.pumpWidget(MaterialApp(
        home: HomeScreen(initialReminders: userReminders),
      ));
      await tester.pumpAndSettle();

      // Card details verification
      expect(find.text('Team Sync'), findsOneWidget);
      expect(find.text('Study Flutter'), findsOneWidget);
      expect(find.text('Weekly team meeting'), findsOneWidget);
      expect(find.text('Read documentation and widgets'), findsOneWidget);

      // Repeat, category, and status displayed (priority is carried by left accent bar)
      expect(find.text('Repeat: Weekly'), findsOneWidget);
      expect(find.text('Repeat: Daily'), findsOneWidget);
      expect(find.text('Work'), findsOneWidget);
      expect(find.text('Study'), findsOneWidget);
    });

    testWidgets(
      '4. Date and Time fields in Add Reminder modal are automatically populated, read-only, and provide pickers',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await tester.pumpAndSettle();

        // Tap Add Reminder FAB
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();

        // Verify Calendar and Clock icons
        expect(find.byIcon(Icons.calendar_today_rounded), findsOneWidget);
        expect(find.byIcon(Icons.access_time_rounded), findsOneWidget);

        // Find Date and Time TextFields
        final dateFieldFinder = find.widgetWithText(TextField, 'Date');
        final timeFieldFinder = find.widgetWithText(TextField, 'Time');

        final TextField dateField = tester.widget(dateFieldFinder);
        final TextField timeField = tester.widget(timeFieldFinder);

        // Read-only verification
        expect(dateField.readOnly, isTrue);
        expect(timeField.readOnly, isTrue);

        // Pre-populated default values
        final todayStr = HomeScreen.formatDisplayDate(DateTime.now());
        expect(dateField.controller?.text, equals(todayStr));
        expect(timeField.controller?.text, isNotEmpty);

        // Tap calendar icon to open Material DatePicker
        await tester.tap(find.byIcon(Icons.calendar_today_rounded));
        await tester.pumpAndSettle();

        // Material Date Picker appears
        expect(find.byType(DatePickerDialog), findsOneWidget);

        // Tap OK to confirm
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        // Tap clock icon to open Material TimePicker
        await tester.tap(find.byIcon(Icons.access_time_rounded));
        await tester.pumpAndSettle();

        // Material Time Picker appears
        expect(find.byType(TimePickerDialog), findsOneWidget);

        // Tap OK to confirm
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        // Cancel modal
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
      },
    );
  });
}
