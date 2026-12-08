import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reminder/Screens/home.dart';
import 'package:reminder/services/notification_service.dart';
import 'package:reminder/services/pref_service.dart';
import 'package:reminder/utils/shared_pref_util.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class FakeNotificationsPlugin extends Fake
    implements FlutterLocalNotificationsPlugin {
  final List<int> cancelledIds = [];
  final List<Map<String, dynamic>> scheduledCalls = [];

  @override
  Future<void> cancel(int id, {String? tag}) async {
    cancelledIds.add(id);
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
    });
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    tz.initializeTimeZones();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'userId': 'user_widget_test',
      'userName': 'Tester',
      'pref_notifications_enabled': true,
    });
    await SharedPrefUtil.init();
    NotificationService.setMockPlugin(FakeNotificationsPlugin());
    PrefService.setMockHandler((payload) async {
      return {'success': true, 'id': 'REM-MOCK-NEW'};
    });
  });

  tearDown(() {
    NotificationService.reset();
    PrefService.setMockHandler(null);
  });

  group('Custom Repeat Widget & UI Tests', () {
    testWidgets(
      '1. Add Reminder modal displays Custom Repeat option and day chips',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await tester.pumpAndSettle();

        // Tap FAB to open modal
        final fab = find.byType(FloatingActionButton);
        expect(fab, findsOneWidget);
        await tester.tap(fab);
        await tester.pumpAndSettle();

        expect(find.text('Add New Reminder'), findsOneWidget);

        // Tap the 'Custom' Repeat ChoiceChip
        final customChip = find.widgetWithText(ChoiceChip, 'Custom');
        expect(customChip, findsOneWidget);
        await tester.ensureVisible(customChip);
        await tester.tap(customChip);
        await tester.pumpAndSettle();

        // Should now show "Select Repeat Days" and "Example: Mon, Wed, Fri"
        expect(find.text('Select Repeat Days'), findsOneWidget);
        expect(find.text('Example: Mon, Wed, Fri'), findsOneWidget);

        // Weekday chips Mon..Sun should all be present
        expect(find.text('Mon'), findsOneWidget);
        expect(find.text('Tue'), findsOneWidget);
        expect(find.text('Wed'), findsOneWidget);
        expect(find.text('Thu'), findsOneWidget);
        expect(find.text('Fri'), findsOneWidget);
        expect(find.text('Sat'), findsOneWidget);
        expect(find.text('Sun'), findsOneWidget);
      },
    );

    testWidgets(
      '2. Rejects saving when Custom repeat has zero selected days',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await tester.pumpAndSettle();

        // Open modal
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();

        // Fill Title
        final titleField = find.widgetWithText(TextField, 'Title');
        await tester.enterText(titleField, 'Empty Days Reminder');

        // Select 'Custom' repeat ChoiceChip
        final customChip = find.widgetWithText(ChoiceChip, 'Custom');
        await tester.ensureVisible(customChip);
        await tester.tap(customChip);
        await tester.pumpAndSettle();

        // Deselect the example days (Mon, Wed, Fri) by tapping each one
        await tester.tap(find.text('Mon'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Wed'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Fri'));
        await tester.pumpAndSettle();

        // Try to save by tapping 'Create Reminder'
        await tester.tap(find.text('Create Reminder'));
        await tester.pumpAndSettle();

        // Validation error must appear
        expect(find.text('Please select at least one day for custom repeat'), findsAtLeast(1));

        // Modal should NOT have closed
        expect(find.text('Add New Reminder'), findsOneWidget);
      },
    );

    testWidgets(
      '3. Saves Custom Repeat with selected days and displays in dashboard list',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(const MaterialApp(
          home: HomeScreen(initialReminders: []),
        ));
        await tester.pumpAndSettle();

        // Open modal
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();

        // Fill Title
        await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Gym Routine');

        // Select 'Custom' repeat ChoiceChip
        final customChip = find.widgetWithText(ChoiceChip, 'Custom');
        await tester.ensureVisible(customChip);
        await tester.tap(customChip);
        await tester.pumpAndSettle();

        // Tap Example button to quickly ensure Mon, Wed, Fri are selected
        await tester.tap(find.text('Example: Mon, Wed, Fri'));
        await tester.pumpAndSettle();

        // Also add Saturday
        await tester.tap(find.text('Sat'));
        await tester.pumpAndSettle();

        // Save
        await tester.tap(find.text('Create Reminder'));
        await tester.pumpAndSettle();

        // Modal closed
        expect(find.text('Add New Reminder'), findsNothing);

        // Reminder card now visible with custom repeat string
        expect(find.text('Gym Routine'), findsOneWidget);
        expect(find.text('Repeat: Custom: Mon, Wed, Fri, Sat'), findsOneWidget);
      },
    );

    testWidgets(
      '4. Loads saved repeat days when editing an existing reminder',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final existingReminder = Reminder(
          id: 'REM-SAVED-1',
          userId: 'user_widget_test',
          title: 'Yoga Class',
          description: 'Morning stretches',
          category: 'Health',
          priority: 'High',
          date: DateTime(2026, 10, 20),
          time: const TimeOfDay(hour: 8, minute: 0),
          repeat: 'Custom: Tue, Thu',
          completed: false,
        );

        await tester.pumpWidget(MaterialApp(
          home: HomeScreen(initialReminders: [existingReminder]),
        ));
        await tester.pumpAndSettle();

        expect(find.text('Yoga Class'), findsOneWidget);
        expect(find.text('Repeat: Custom: Tue, Thu'), findsOneWidget);

        // Tap Edit button on card
        final editButton = find.byIcon(Icons.edit_outlined);
        expect(editButton, findsOneWidget);
        await tester.tap(editButton);
        await tester.pumpAndSettle();

        // Edit modal opened
        expect(find.text('Edit Reminder'), findsOneWidget);

        // Should have "Custom" Repeat ChoiceChip selected
        final customChipWidget = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Custom'));
        expect(customChipWidget.selected, isTrue);

        // Should show day chips with saved repeat summary
        expect(find.text('Repeats every Tue, Thu'), findsOneWidget);

        // Add Sunday and save
        await tester.tap(find.text('Sun'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Save Changes'));
        await tester.pumpAndSettle();

        // Modal closed
        expect(find.text('Edit Reminder'), findsNothing);

        // Card should reflect updated repeat
        expect(find.text('Repeat: Custom: Tue, Thu, Sun'), findsOneWidget);
      },
    );
  });
}
