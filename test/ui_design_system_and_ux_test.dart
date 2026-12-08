import 'package:alarm/alarm.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reminder/Screens/alarm_ring_screen.dart';
import 'package:reminder/Screens/home.dart';
import 'package:reminder/Screens/login.dart';
import 'package:reminder/Screens/profile.dart';
import 'package:reminder/Screens/splash.dart';
import 'package:reminder/services/alarm_service.dart';
import 'package:reminder/services/notification_service.dart';
import 'package:reminder/theme/app_theme.dart';
import 'package:reminder/widgets/app_logo.dart';
import 'package:reminder/utils/shared_pref_util.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.example.reminder/alarm_control'),
      (MethodCall call) async => true,
    );
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'isLoggedIn': true,
      'userId': 'ui_test_user',
      'userName': 'Alex Morgan',
      'userEmail': 'alex@example.com',
    });
    await SharedPrefUtil.init();
    AlarmService.enableMockMode();
  });

  tearDown(() {
    AlarmService.resetMock();
    NotificationService.reset();
    debugDefaultTargetPlatformOverride = null;
  });

  group('Design System & Theme Lock', () {
    test('AppColors light/dark lock Soft Lavender & Periwinkle Purple tokens and semantic accents', () {
      expect(AppColors.light.background, const Color(0xFFFFFFFF));
      expect(AppColors.light.surface, const Color(0xFFFFFFFF));
      expect(AppColors.light.surfaceAlt, const Color(0xFFF8F9FE));
      expect(AppColors.light.border, const Color(0xFFE2E8F0));
      expect(AppColors.light.textPrimary, const Color(0xFF0F172A));
      expect(AppColors.light.textSecondary, const Color(0xFF475569));
      expect(AppColors.light.textHint, const Color(0xFF6B6F8D));
      expect(AppColors.light.primary, const Color(0xFF6C63FF));
      expect(AppColors.light.primarySoft, const Color(0xFFEDEBFD));
      expect(AppColors.light.chipBg, const Color(0xFFEDEBFD));

      expect(AppColors.dark.background, const Color(0xFF0F101A));
      expect(AppColors.dark.surface, const Color(0xFF181A2A));
      expect(AppColors.dark.border, const Color(0xFF2B2E45));
      expect(AppColors.dark.primary, const Color(0xFF6C63FF));
      expect(AppColors.dark.success, const Color(0xFF10B981));

      expect(AppRadii.sm, 8.0);
      expect(AppRadii.md, 12.0);
      expect(AppRadii.lg, 16.0);
      expect(AppRadii.xl, 24.0);
      expect(AppRadii.pill, 999.0);
    });

    test('AppTheme uses platform sans on iOS and Roboto on Android', () {
      try {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        expect(AppTheme.light.textTheme.bodyMedium?.fontFamily, 'CupertinoSystemText');
        expect(AppTheme.dark.textTheme.bodyMedium?.fontFamily, 'CupertinoSystemText');
        expect(AppTheme.light.dialogTheme.titleTextStyle?.fontFamily, isNull);

        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        expect(AppTheme.light.textTheme.bodyMedium?.fontFamily, 'Roboto');
        expect(AppTheme.light.dialogTheme.titleTextStyle?.fontFamily, 'Roboto');
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('SplashScreen light mode uses Pure White background and Soft Lavender AppLogo', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: ThemeMode.light,
          home: const MediaQuery(
            data: MediaQueryData(size: Size(400, 800), disableAnimations: true),
            child: SplashScreen(delay: Duration(seconds: 5)),
          ),
        ),
      );

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, AppColors.light.background);
      expect(find.text('Smart Reminder'), findsOneWidget);

      final iconContainer = tester.widget<Container>(
        find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.constraints?.maxWidth == 140 &&
              w.constraints?.maxHeight == 140,
        ),
      );
      final decoration = iconContainer.decoration as BoxDecoration;
      expect(decoration.color, const Color(0xFFDDD8FF));
      expect(decoration.borderRadius, BorderRadius.circular(38));

      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });

    testWidgets('SplashScreen honors dark theme and disableAnimations', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: ThemeMode.dark,
          home: const MediaQuery(
            data: MediaQueryData(size: Size(400, 800), disableAnimations: true),
            child: SplashScreen(delay: Duration(seconds: 5)),
          ),
        ),
      );

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, AppColors.dark.background);
      expect(find.text('Smart Reminder'), findsOneWidget);

      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });

    testWidgets('HomeScreen header renders shared AppLogo matching SplashScreen', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const HomeScreen(initialReminders: []),
        ),
      );
      await tester.pumpAndSettle();

      final logo = tester.widget<AppLogo>(find.byType(AppLogo));
      expect(logo.size, 44);
      expect(find.descendant(of: find.byType(AppLogo), matching: find.byIcon(Icons.notifications_rounded)), findsOneWidget);
      expect(find.descendant(of: find.byType(AppLogo), matching: find.byIcon(Icons.check_rounded)), findsOneWidget);
    });
  });

  group('Navigation & Auth Polish', () {
    testWidgets('LoginScreen removes wave emoji and hides Back button when root route', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const LoginScreen(),
        ),
      );

      expect(find.text('Welcome Back'), findsOneWidget);
      expect(find.text('Welcome Back 👋'), findsNothing);
      expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsNothing);
    });

    testWidgets('Profile tab switches cleanly inside HomeScreen IndexedStack without back arrow', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const HomeScreen(initialReminders: []),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();

      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsNothing);
    });
  });

  group('Home Declutter, Filter/Sort, Cards & Form Validation', () {
    testWidgets('Search clear button, Filter sheet, Sort sheet, and Clear filters empty state work', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final items = [
        Reminder(
          id: 'r1',
          userId: 'ui_test_user',
          title: 'Low Afternoon Note',
          description: 'Review draft',
          category: 'Personal',
          priority: 'Low',
          date: DateTime(2026, 12, 8),
          time: const TimeOfDay(hour: 9, minute: 0),
        ),
        Reminder(
          id: 'r2',
          userId: 'ui_test_user',
          title: 'Urgent Clinic Call',
          description: 'Book test',
          category: 'Medicine',
          priority: 'High',
          date: DateTime(2026, 12, 8),
          time: const TimeOfDay(hour: 15, minute: 0),
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: HomeScreen(initialReminders: items),
        ),
      );
      await tester.pumpAndSettle();

      // Priority pills were removed from cards; category chips remain (max 2 pills per card)
      expect(find.text('Low'), findsNothing);
      expect(find.text('High'), findsNothing);
      expect(find.text('Medicine'), findsOneWidget);

      // Sort by Priority moves High Urgent Clinic Call above Low Afternoon Note
      await tester.tap(find.byIcon(Icons.sort));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Priority'));
      await tester.pumpAndSettle();

      final lowY = tester.getTopLeft(find.text('Low Afternoon Note')).dy;
      final highY = tester.getTopLeft(find.text('Urgent Clinic Call')).dy;
      expect(highY, lessThan(lowY));

      // Filter by High Priority
      await tester.tap(find.byIcon(Icons.tune));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'High Priority'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(find.text('Urgent Clinic Call'), findsOneWidget);
      expect(find.text('Low Afternoon Note'), findsNothing);

      // Search with clear button -> No matching reminders -> Clear filters
      await tester.enterText(find.byType(TextField).first, 'NonExistent');
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);
      expect(find.text('No matching reminders'), findsOneWidget);

      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();
      expect(find.text('Low Afternoon Note'), findsOneWidget);
      expect(find.text('Urgent Clinic Call'), findsOneWidget);
    });

    testWidgets('Edit modal validates empty Title, uses Segmented Priority + Chips, and guards unsaved dismissal', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const HomeScreen(initialReminders: []),
        ),
      );
      await tester.pumpAndSettle();

      // Open modal via inline Add Reminder CTA
      await tester.tap(find.text('Add Reminder').last);
      await tester.pumpAndSettle();

      // Submit empty title -> shows inline error
      await tester.tap(find.text('Create Reminder'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter a reminder title'), findsOneWidget);

      // Tap Priority 'High' and Category 'Medicine' ChoiceChip
      await tester.tap(find.text('High'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Medicine'));
      await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Evening Meds');
      await tester.pumpAndSettle();

      // Error clears as user enters text
      expect(find.text('Please enter a reminder title'), findsNothing);

      // Tapping close triggers Discard changes guard because Title has unsaved text
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);

      await tester.tap(find.text('Keep Editing'));
      await tester.pumpAndSettle();
      expect(find.text('Add New Reminder'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('Add New Reminder'), findsNothing);
    });

    testWidgets('Tapping reminder card opens Edit Reminder modal and action buttons have >=44x44 tap targets', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final rem = Reminder(
        id: 'tap-edit-1',
        userId: 'ui_test_user',
        title: 'Dentist Visit',
        description: 'Bring X-ray',
        category: 'Health',
        priority: 'Medium',
        date: DateTime(2026, 12, 8),
        time: const TimeOfDay(hour: 11, minute: 0),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: HomeScreen(initialReminders: [rem]),
        ),
      );
      await tester.pumpAndSettle();

      final editSize = tester.getSize(find.widgetWithIcon(IconButton, Icons.edit_outlined));
      final moreSize = tester.getSize(find.widgetWithIcon(IconButton, Icons.more_vert_rounded));
      expect(editSize.width, greaterThanOrEqualTo(44));
      expect(editSize.height, greaterThanOrEqualTo(44));
      expect(moreSize.width, greaterThanOrEqualTo(44));
      expect(moreSize.height, greaterThanOrEqualTo(44));

      await tester.tap(find.text('Dentist Visit'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Reminder'), findsOneWidget);
    });
  });

  group('AlarmRingScreen Platform & Reduced Motion', () {
    testWidgets(
      'Hides Android hardware button hint on iOS and honors disableAnimations',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(414, 896),
                disableAnimations: true,
              ),
              child: AlarmRingScreen(
                enableClockTimer: false,
                alarmSettings: AlarmSettings(
                  id: 901,
                  dateTime: DateTime.now(),
                  assetAudioPath: 'assets/audio/medicine_alarm.wav',
                  notificationSettings: const NotificationSettings(
                    title: 'Take Evening Medication',
                    body: 'With water',
                  ),
                ),
                title: 'Take Evening Medication',
                category: 'Medicine',
                reminderId: 'med-901',
              ),
            ),
          ),
        );

        expect(find.text('Power button: Complete  |  Volume button: Snooze 5 min'), findsNothing);
        expect(find.text('Complete'), findsOneWidget);
        expect(find.text('Snooze 5 min'), findsOneWidget);

        final alarmIcon = tester.widget<Icon>(find.byIcon(Icons.alarm));
        expect(alarmIcon.color, AppColors.dark.danger);

        final completeButton = tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Complete'),
        );
        expect(
          completeButton.style?.backgroundColor?.resolve({}),
          AppColors.dark.success,
        );

        await tester.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  });
}
