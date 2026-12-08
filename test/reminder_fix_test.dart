import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reminder/Screens/home.dart';
import 'package:reminder/utils/holiday_util.dart';

void main() {
  group('1. Time Format Tests', () {
    test('Converts Google Sheets 1899 time string to 10:00 AM', () {
      const raw = 'Sat Dec 30 1899 10:00:00 GMT+0521 (India Standard Time)';
      final formatted = HomeScreen.formatTime(raw);
      expect(formatted, equals('10:00 AM'));
      expect(formatted.contains('1899'), isFalse);
      expect(formatted.contains('Dec 30'), isFalse);
    });

    test('Converts 24-hr afternoon time to 2:30 PM', () {
      const raw = 'Sat Dec 30 1899 14:30:00 GMT+0530 (IST)';
      final formatted = HomeScreen.formatTime(raw);
      expect(formatted, equals('2:30 PM'));
      expect(formatted.contains('1899'), isFalse);
    });

    test('Converts midnight 1899 time to 12:00 AM', () {
      const raw = 'Sat Dec 30 1899 00:00:00 GMT+0521';
      final formatted = HomeScreen.formatTime(raw);
      expect(formatted, equals('12:00 AM'));
      expect(formatted.contains('1899'), isFalse);
    });

    test('Converts ISO 8601 string to 10:00 AM', () {
      const raw = '1899-12-30T10:00:00.000Z';
      final formatted = HomeScreen.formatTime(raw);
      expect(formatted, equals('10:00 AM'));
      expect(formatted.contains('1899'), isFalse);
    });

    test('Converts 24-hr time with seconds "10:00:00" to 10:00 AM', () {
      const raw = '10:00:00';
      final formatted = HomeScreen.formatTime(raw);
      expect(formatted, equals('10:00 AM'));
    });

    test('Preserves existing clean 12-hour values unchanged', () {
      expect(HomeScreen.formatTime('10:00 AM'), equals('10:00 AM'));
      expect(
        HomeScreen.formatTime('Today • 2:00 PM'),
        equals('Today • 2:00 PM'),
      );
      expect(
        HomeScreen.formatTime('Today • 10:30 AM - 11:30 AM'),
        equals('Today • 10:30 AM - 11:30 AM'),
      );
    });

    test('Handles date prefix with 1899 Google Sheets time', () {
      const raw =
          '2026-09-25 • Sat Dec 30 1899 10:00:00 GMT+0521 (India Standard Time)';
      final formatted = HomeScreen.formatTime(raw);
      expect(formatted, equals('10:00 AM'));
      expect(formatted.contains('1899'), isFalse);
    });
  });

  group('2. Date Strip Generation Tests', () {
    test('generateDays creates 6 days centered on today at index 2', () {
      final baseDate = DateTime(2026, 9, 24); // Thursday, Sep 24
      final days = HomeScreen.generateDays(baseDate);

      expect(days.length, equals(6));

      // Day -2: Tuesday 22
      expect(days[0]['day'], equals('TUE'));
      expect(days[0]['date'], equals('22'));

      // Day -1: Wednesday 23
      expect(days[1]['day'], equals('WED'));
      expect(days[1]['date'], equals('23'));

      // Day 0: Thursday 24 (Today at index 2)
      expect(days[2]['day'], equals('THU'));
      expect(days[2]['date'], equals('24'));

      // Day +1: Friday 25
      expect(days[3]['day'], equals('FRI'));
      expect(days[3]['date'], equals('25'));

      // Day +2: Saturday 26
      expect(days[4]['day'], equals('SAT'));
      expect(days[4]['date'], equals('26'));

      // Day +3: Sunday 27
      expect(days[5]['day'], equals('SUN'));
      expect(days[5]['date'], equals('27'));
    });

    test('DateFormat EEEE, MMM d matches required header format', () {
      final beforeMidnight = DateTime(2026, 9, 24, 23, 59);
      final afterMidnight = DateTime(2026, 9, 25, 0, 1);

      expect(
        DateFormat('EEEE, MMM d').format(beforeMidnight),
        equals('Thursday, Sep 24'),
      );
      expect(
        DateFormat('EEEE, MMM d').format(afterMidnight),
        equals('Friday, Sep 25'),
      );
    });
  });

  group('3. RenderFlex Overflow Prevention Tests', () {
    testWidgets(
      'Reminder card bottom Row never overflows even with long time in narrow 250px container',
      (WidgetTester tester) async {
        const extremelyLongTime =
            'Sat Dec 30 1899 10:00:00 GMT+0521 (India Standard Time) Extra Long Unformatted String';
        final displayTime = HomeScreen.formatTime(extremelyLongTime);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 250, // narrow container
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.access_time_rounded,
                              size: 14,
                              color: Color(0xFF4F46E5),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                displayTime,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            constraints: const BoxConstraints(),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            icon: const Icon(
                              Icons.edit_outlined,
                              size: 18,
                              color: Color(0xFF64748B),
                            ),
                            onPressed: () {},
                          ),
                          IconButton(
                            constraints: const BoxConstraints(),
                            padding: EdgeInsets.zero,
                            icon: const Icon(
                              Icons.more_vert_rounded,
                              size: 18,
                              color: Color(0xFF64748B),
                            ),
                            onPressed: () {},
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pump();

        // Check that time text rendered as "10:00 AM"
        expect(find.text('10:00 AM'), findsOneWidget);

        // Check both action buttons are visible and present
        expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
        expect(find.byIcon(Icons.more_vert_rounded), findsOneWidget);

        // Verify zero layout overflow exception occurred
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Reminder card bottom Row with unformatted long string also truncates with ellipsis without overflow',
      (WidgetTester tester) async {
        const rawLongString =
            'Sat Dec 30 1899 10:00:00 GMT+0521 (India Standard Time) Overflow Stress Test Text';

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 200, // very narrow container
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(
                              Icons.access_time_rounded,
                              size: 14,
                              color: Color(0xFF4F46E5),
                            ),
                            SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                rawLongString,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            constraints: const BoxConstraints(),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            icon: const Icon(
                              Icons.edit_outlined,
                              size: 18,
                              color: Color(0xFF64748B),
                            ),
                            onPressed: () {},
                          ),
                          IconButton(
                            constraints: const BoxConstraints(),
                            padding: EdgeInsets.zero,
                            icon: const Icon(
                              Icons.more_vert_rounded,
                              size: 18,
                              color: Color(0xFF64748B),
                            ),
                            onPressed: () {},
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pump();

        expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
        expect(find.byIcon(Icons.more_vert_rounded), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('4. Time-based Greeting Tests', () {
    test('Calculates Good Morning between 5:00 AM and 11:59 AM', () {
      expect(
        HomeScreen.calculateGreeting(DateTime(2026, 9, 25, 5, 0)),
        equals('Good Morning'),
      );
      expect(
        HomeScreen.calculateGreeting(DateTime(2026, 9, 25, 9, 30)),
        equals('Good Morning'),
      );
      expect(
        HomeScreen.calculateGreeting(DateTime(2026, 9, 25, 11, 59)),
        equals('Good Morning'),
      );
    });

    test('Calculates Good Afternoon between 12:00 PM and 4:59 PM', () {
      expect(
        HomeScreen.calculateGreeting(DateTime(2026, 9, 25, 12, 0)),
        equals('Good Afternoon'),
      );
      expect(
        HomeScreen.calculateGreeting(DateTime(2026, 9, 25, 14, 15)),
        equals('Good Afternoon'),
      );
      expect(
        HomeScreen.calculateGreeting(DateTime(2026, 9, 25, 16, 59)),
        equals('Good Afternoon'),
      );
    });

    test('Calculates Good Evening between 5:00 PM and 4:59 AM', () {
      expect(
        HomeScreen.calculateGreeting(DateTime(2026, 9, 25, 17, 0)),
        equals('Good Evening'),
      );
      expect(
        HomeScreen.calculateGreeting(DateTime(2026, 9, 25, 21, 0)),
        equals('Good Evening'),
      );
      expect(
        HomeScreen.calculateGreeting(DateTime(2026, 9, 25, 23, 59)),
        equals('Good Evening'),
      );
      expect(
        HomeScreen.calculateGreeting(DateTime(2026, 9, 25, 3, 0)),
        equals('Good Evening'),
      );
    });
  });

  group('5. Date and Time Display Formatting Tests', () {
    test('Combines today date and formatted time cleanly', () {
      final now = DateTime.now();
      final todayStr =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      expect(
        HomeScreen.buildDateTimeDisplay(todayStr, '10:00 AM'),
        equals('Today • 10:00 AM'),
      );
    });

    test(
      'Preserves existing "Today • 2:00 PM" without duplicating Today prefix',
      () {
        expect(
          HomeScreen.buildDateTimeDisplay('Today', 'Today • 2:00 PM'),
          equals('Today • 2:00 PM'),
        );
      },
    );

    test('Displays non-today date with time', () {
      expect(
        HomeScreen.buildDateTimeDisplay('2026-12-25', '10:00 AM'),
        equals('Dec 25 • 10:00 AM'),
      );
    });

    test('Cleans 1899 date and returns formatted time with date', () {
      const raw1899 = 'Sat Dec 30 1899 14:30:00 GMT+0530 (India Standard Time)';
      expect(
        HomeScreen.buildDateTimeDisplay('Today', raw1899),
        equals('Today • 2:30 PM'),
      );
    });
  });

  group('6. Dynamic Home Dashboard Widget Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({
        'userName': 'Alex Morgan',
        'userEmail': 'alex.morgan@example.com',
        'userId': '',
      });
    });

    testWidgets(
      'Dashboard renders header, search, and FAB with removed sections',
      (WidgetTester tester) async {
        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await tester.pumpAndSettle();

        // Header components (eyebrow replaced by contextual greeting+pending subtitle, redundant bell removed)
        expect(find.text('SMART REMINDER'), findsNothing);
        expect(find.text('Home Reminders'), findsOneWidget);
        expect(find.text('Alex Morgan'), findsNothing);
        expect(find.textContaining('All caught up'), findsOneWidget);

        // Search bar
        expect(find.byType(TextField), findsWidgets);
        expect(find.text('Search reminders...'), findsOneWidget);

        // Horizontal Calendar widget present
        expect(find.byIcon(Icons.calendar_month), findsWidgets);

        // Statistics cards removed
        expect(find.text('Total Reminders'), findsNothing);
        expect(find.text('Completed Reminders'), findsNothing);

        // Categories section removed
        expect(find.text('See All (5)'), findsNothing);

        // Reminder section header
        expect(find.text("Today's Reminders"), findsOneWidget);

        // Floating Action Button + inline Add Reminder empty-state CTA
        expect(find.byType(FloatingActionButton), findsOneWidget);
        expect(find.byIcon(Icons.add_rounded), findsWidgets);
      },
    );

    testWidgets('Search instantly filters reminders by title and category', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(MaterialApp(
        home: HomeScreen(
          initialReminders: [
            Reminder(
              title: "Quarterly Strategy Revi...",
              fullTitle: "Quarterly Strategy Review",
              description:
                  "Prepare presentation slides and review Q3 performance metrics with the executive team.",
              category: "Work",
              priority: "High",
              date: DateTime.now(),
              time: const TimeOfDay(hour: 10, minute: 30),
            ),
            Reminder(
              title: "Submit UX Case Stud...",
              fullTitle: "Submit UX Case Study",
              description:
                  "Finalize high-fidelity prototypes and push deliverables to Google Drive.",
              category: "Study",
              priority: "High",
              date: DateTime.now(),
              time: const TimeOfDay(hour: 17, minute: 0),
            ),
            Reminder(
              title: "Weekly Grocery Run",
              fullTitle: "Weekly Grocery Run & Essentials",
              description:
                  "Buy fresh vegetables, fruits, and almond milk from the farmers market.",
              category: "Shopping",
              priority: "Medium",
              date: DateTime.now(),
              time: const TimeOfDay(hour: 18, minute: 30),
            ),
          ],
        ),
      ));
      await tester.pumpAndSettle();

      // Initially multiple reminders are visible
      expect(find.text('Quarterly Strategy Revi...'), findsOneWidget);
      expect(find.text('Weekly Grocery Run'), findsOneWidget);

      // Search for "Grocery"
      await tester.enterText(find.byType(TextField).first, 'Grocery');
      await tester.pumpAndSettle();

      // Only Grocery run should match
      expect(find.text('Weekly Grocery Run'), findsOneWidget);
      expect(find.text('Quarterly Strategy Revi...'), findsNothing);

      // Search for category "Study"
      await tester.enterText(find.byType(TextField).first, 'Study');
      await tester.pumpAndSettle();

      expect(find.text('Submit UX Case Stud...'), findsOneWidget);
      expect(find.text('Weekly Grocery Run'), findsNothing);

      // Search non-existing term shows distinct search/filter empty state with Clear filters button
      await tester.enterText(find.byType(TextField).first, 'XYZNonExistent');
      await tester.pumpAndSettle();

      expect(find.text('No matching reminders'), findsOneWidget);
      expect(find.text('Clear filters'), findsOneWidget);
    });

    testWidgets(
      'Tapping FAB opens Add Reminder modal with all required fields',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await tester.pumpAndSettle();

        // Tap "Add Reminder" FAB
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();

        // Verify modal elements
        expect(find.text('Add New Reminder'), findsOneWidget);
        expect(find.text('Title'), findsOneWidget);
        expect(find.text('Description'), findsOneWidget);
        expect(find.text('Category'), findsOneWidget);
        expect(find.text('Priority'), findsOneWidget);
        expect(find.text('Date'), findsOneWidget);
        expect(find.text('Time'), findsOneWidget);
        expect(find.text('Repeat'), findsOneWidget);
        expect(find.text('Cancel'), findsOneWidget);
        expect(find.text('Create Reminder'), findsOneWidget);

        // Tap Cancel to dismiss
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        expect(find.text('Add New Reminder'), findsNothing);
      },
    );
  });

  group('7. Holiday Calculation Tests Across Years', () {
    test(
      'Calculates Easter Sunday dynamically for past, present, and future years',
      () {
        expect(
          HolidayUtil.getEasterSunday(2024),
          equals(DateTime(2024, 3, 31)),
        );
        expect(
          HolidayUtil.getEasterSunday(2025),
          equals(DateTime(2025, 4, 20)),
        );
        expect(HolidayUtil.getEasterSunday(2026), equals(DateTime(2026, 4, 5)));
        expect(
          HolidayUtil.getEasterSunday(2030),
          equals(DateTime(2030, 4, 21)),
        );
        expect(HolidayUtil.getEasterSunday(1999), equals(DateTime(1999, 4, 4)));
      },
    );

    test('Calculates Good Friday 2 days before Easter Sunday', () {
      final holidays2026 = HolidayUtil.getHolidaysForDate(DateTime(2026, 4, 3));
      expect(holidays2026.any((h) => h.name == 'Good Friday'), isTrue);

      final holidays2024 = HolidayUtil.getHolidaysForDate(
        DateTime(2024, 3, 29),
      );
      expect(holidays2024.any((h) => h.name == 'Good Friday'), isTrue);
    });

    test('Calculates Thanksgiving dynamically as 4th Thursday in November', () {
      // 2024: Nov 28
      final holidays2024 = HolidayUtil.getHolidaysForDate(
        DateTime(2024, 11, 28),
      );
      expect(holidays2024.any((h) => h.name == 'Thanksgiving Day'), isTrue);

      // 2025: Nov 27
      final holidays2025 = HolidayUtil.getHolidaysForDate(
        DateTime(2025, 11, 27),
      );
      expect(holidays2025.any((h) => h.name == 'Thanksgiving Day'), isTrue);

      // 2026: Nov 26
      final holidays2026 = HolidayUtil.getHolidaysForDate(
        DateTime(2026, 11, 26),
      );
      expect(holidays2026.any((h) => h.name == 'Thanksgiving Day'), isTrue);
    });

    test(
      'Calculates fixed holidays across any year past, present, and future',
      () {
        for (final year in [1995, 2024, 2026, 2035, 2050]) {
          // New Year's Day: Jan 1
          final newYear = HolidayUtil.getHolidaysForDate(DateTime(year, 1, 1));
          expect(newYear.any((h) => h.name == "New Year's Day"), isTrue);

          // Republic Day: Jan 26
          final republicDay = HolidayUtil.getHolidaysForDate(
            DateTime(year, 1, 26),
          );
          expect(republicDay.any((h) => h.name == 'Republic Day'), isTrue);

          // Makar Sankranti / Pongal: Jan 14
          final sankranti = HolidayUtil.getHolidaysForDate(
            DateTime(year, 1, 14),
          );
          expect(
            sankranti.any((h) => h.name.contains('Makar Sankranti')),
            isTrue,
          );

          // Dr. B.R. Ambedkar Jayanti: Apr 14
          final ambedkar = HolidayUtil.getHolidaysForDate(
            DateTime(year, 4, 14),
          );
          expect(
            ambedkar.any((h) => h.name.contains('Ambedkar Jayanti')),
            isTrue,
          );

          // Independence Day: Aug 15
          final independence = HolidayUtil.getHolidaysForDate(
            DateTime(year, 8, 15),
          );
          expect(independence.any((h) => h.name == 'Independence Day'), isTrue);

          // Mahatma Gandhi Jayanti: Oct 2
          final gandhi = HolidayUtil.getHolidaysForDate(DateTime(year, 10, 2));
          expect(gandhi.any((h) => h.name.contains('Gandhi Jayanti')), isTrue);

          // Christmas Day: Dec 25
          final christmas = HolidayUtil.getHolidaysForDate(
            DateTime(year, 12, 25),
          );
          expect(christmas.any((h) => h.name == 'Christmas Day'), isTrue);
        }
      },
    );

    test('Calculates dynamic Indian festivals correctly across years', () {
      // 2026
      expect(
        HolidayUtil.getHolidaysForDate(
          DateTime(2026, 11, 8),
        ).any((h) => h.name.contains('Diwali')),
        isTrue,
      );
      expect(
        HolidayUtil.getHolidaysForDate(
          DateTime(2026, 3, 4),
        ).any((h) => h.name == 'Holi'),
        isTrue,
      );
      expect(
        HolidayUtil.getHolidaysForDate(
          DateTime(2026, 2, 15),
        ).any((h) => h.name == 'Maha Shivratri'),
        isTrue,
      );
      expect(
        HolidayUtil.getHolidaysForDate(
          DateTime(2026, 9, 14),
        ).any((h) => h.name == 'Ganesh Chaturthi'),
        isTrue,
      );
      expect(
        HolidayUtil.getHolidaysForDate(
          DateTime(2026, 9, 4),
        ).any((h) => h.name == 'Krishna Janmashtami'),
        isTrue,
      );
      expect(
        HolidayUtil.getHolidaysForDate(
          DateTime(2026, 8, 28),
        ).any((h) => h.name == 'Raksha Bandhan'),
        isTrue,
      );
      expect(
        HolidayUtil.getHolidaysForDate(
          DateTime(2026, 11, 24),
        ).any((h) => h.name.contains('Guru Nanak Jayanti')),
        isTrue,
      );

      // 2025
      expect(
        HolidayUtil.getHolidaysForDate(
          DateTime(2025, 10, 20),
        ).any((h) => h.name.contains('Diwali')),
        isTrue,
      );
      expect(
        HolidayUtil.getHolidaysForDate(
          DateTime(2025, 3, 14),
        ).any((h) => h.name == 'Holi'),
        isTrue,
      );

      // 2024
      expect(
        HolidayUtil.getHolidaysForDate(
          DateTime(2024, 10, 31),
        ).any((h) => h.name.contains('Diwali')),
        isTrue,
      );
      expect(
        HolidayUtil.getHolidaysForDate(
          DateTime(2024, 3, 25),
        ).any((h) => h.name == 'Holi'),
        isTrue,
      );
    });

    test('Returns empty holiday list for non-holiday dates', () {
      final normalDay = HolidayUtil.getHolidaysForDate(DateTime(2026, 7, 10));
      expect(normalDay, isEmpty);
    });
  });

  group('8. Calendar Page View and Navigation Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({
        'userName': 'Alex Morgan',
        'userEmail': 'alex.morgan@example.com',
        'userId': '',
      });
    });

    testWidgets(
      'Tapping Calendar tab in bottom nav opens the Calendar view with dates, weekdays, and legend',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await tester.pumpAndSettle();

        // Tap Calendar tab (index 1) in bottom nav
        await tester.tap(find.text('Calendar'));
        await tester.pumpAndSettle();

        // Calendar Header (no stack back arrow on peer tab)
        expect(find.text('Calendar'), findsWidgets);
        expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsNothing);

        // Weekday headers
        expect(find.text('MON'), findsOneWidget);
        expect(find.text('TUE'), findsOneWidget);
        expect(find.text('WED'), findsOneWidget);
        expect(find.text('THU'), findsOneWidget);
        expect(find.text('FRI'), findsOneWidget);
        expect(find.text('SAT'), findsOneWidget);
        expect(find.text('SUN'), findsOneWidget);

        // Legend items
        expect(find.text('Holiday'), findsWidgets);
        expect(find.text('Reminder'), findsOneWidget);

        // Today button in calendar header
        expect(find.text('Today'), findsWidgets);
      },
    );

    testWidgets(
      'Calendar navigates forward and backward between months/years',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await tester.pumpAndSettle();

        // Switch to Calendar tab
        await tester.tap(find.text('Calendar'));
        await tester.pumpAndSettle();

        final now = DateTime.now();
        final initialMonthStr = DateFormat('MMMM yyyy').format(now);
        expect(find.text(initialMonthStr), findsOneWidget);

        // Tap Next Month chevron
        await tester.tap(find.byIcon(Icons.chevron_right_rounded));
        await tester.pumpAndSettle();

        final nextMonth = DateTime(now.year, now.month + 1, 1);
        final nextMonthStr = DateFormat('MMMM yyyy').format(nextMonth);
        expect(find.text(nextMonthStr), findsOneWidget);

        // Tap Prev Month chevron twice
        await tester.tap(find.byIcon(Icons.chevron_left_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.chevron_left_rounded));
        await tester.pumpAndSettle();

        final prevMonth = DateTime(now.year, now.month - 1, 1);
        final prevMonthStr = DateFormat('MMMM yyyy').format(prevMonth);
        expect(find.text(prevMonthStr), findsOneWidget);

        // Tap Today button to return to current month
        await tester.tap(find.text('Today').first);
        await tester.pumpAndSettle();
      expect(find.text(initialMonthStr), findsOneWidget);
    });

    testWidgets('Switching from Calendar tab back to Home tab returns to Home Dashboard', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await tester.pumpAndSettle();

      // Switch to Calendar
      await tester.tap(find.text('Calendar'));
      await tester.pumpAndSettle();

      expect(find.text('Calendar'), findsWidgets);
      expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsNothing);

      // Tap Home tab
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();

      // We should be back on the Home Dashboard
      expect(find.text('Home Reminders'), findsOneWidget);
      expect(find.text("Today's Reminders"), findsOneWidget);
    });

    testWidgets(
      'Calendar page renders properly and without any RenderFlex overflow',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await tester.pumpAndSettle();

        // Switch to Calendar
        await tester.tap(find.text('Calendar'));
        await tester.pumpAndSettle();

        expect(find.text('Calendar'), findsWidgets);
        expect(find.byIcon(Icons.chevron_left_rounded), findsOneWidget);
        expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);

        // Verify zero layout overflow exception occurred
        expect(tester.takeException(), isNull);
      },
    );
  });
}
