import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reminder/Screens/home.dart';
import 'package:reminder/Screens/profile.dart';
import 'package:reminder/services/alarm_service.dart';
import 'package:reminder/services/notification_service.dart';
import 'package:reminder/services/pref_service.dart';
import 'package:reminder/theme/app_theme.dart';
import 'package:reminder/utils/shared_pref_util.dart';
import 'package:reminder/widgets/user_avatar.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Minimal valid 1x1 transparent PNG
final List<int> _validPngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

Future<void> _flushIo(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late File avatarFile;

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.example.reminder/alarm_control'),
      (MethodCall call) async => true,
    );
    tempDir = await Directory.systemTemp.createTemp('user_avatar_test_');
    avatarFile = File('${tempDir.path}/avatar.png');
    await avatarFile.writeAsBytes(_validPngBytes, flush: true);
  });

  tearDownAll(() async {
    PaintingBinding.instance.imageCache.clear();
    try {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    } catch (_) {}
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'isLoggedIn': true,
      'userId': 'avatar_user_1',
      'userName': 'Alex Morgan',
      'userEmail': 'alex@example.com',
    });
    await SharedPrefUtil.init();
    AlarmService.enableMockMode();
  });

  tearDown(() {
    AlarmService.resetMock();
    NotificationService.reset();
  });

  group('UserAvatar widget tests', () {
    testWidgets('shows fallback initial/icon when no image is set and updates reactively',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: Row(
              children: [
                UserAvatar(size: 44, fallbackText: 'A'),
                UserAvatar(
                  size: 24,
                  fallbackIcon: Icons.person_outline_rounded,
                  transparentWhenFallbackIcon: true,
                ),
              ],
            ),
          ),
        ),
      );
      await _flushIo(tester);

      expect(find.text('A'), findsOneWidget);
      expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
      expect(find.byType(Image), findsNothing);

      // Save user profile image while mounted
      await tester.runAsync(
        () => PrefService.updateUserProfile(
          name: 'Neetyam',
          profileImagePath: avatarFile.path,
        ),
      );
      await _flushIo(tester);

      expect(find.byType(Image), findsNWidgets(2));
      for (final img in tester.widgetList<Image>(find.byType(Image))) {
        expect(img.image, isA<FileImage>());
        expect((img.image as FileImage).file.path, avatarFile.path);
      }

      // Logout clears active session image reactively
      await tester.runAsync(() => PrefService.logout());
      await _flushIo(tester);

      expect(find.byType(Image), findsNothing);
      expect(find.text('A'), findsOneWidget);
      expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
    });

    testWidgets('falls back cleanly when saved image path does not exist on disk',
        (tester) async {
      await tester.runAsync(
        () => PrefService.saveProfileImagePath('${tempDir.path}/missing_avatar.png'),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: UserAvatar(size: 48, fallbackText: 'N'),
          ),
        ),
      );
      await _flushIo(tester);

      expect(find.byType(Image), findsNothing);
      expect(find.text('N'), findsOneWidget);
    });
  });

  group('HomeScreen and ProfileScreen shared profile avatar sync', () {
    testWidgets(
        'displays profile image on Home header, Home bottom nav Profile tab, and Profile hero avatar while Edit Profile keeps its icon',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const HomeScreen(initialReminders: []),
        ),
      );
      await _flushIo(tester);
      await tester.pumpAndSettle();

      // 2 UserAvatar widgets are visible on Home tab (header + bottom nav) and
      // 1 is pre-mounted offstage inside ProfileScreen hero avatar in IndexedStack.
      expect(find.byType(UserAvatar), findsNWidgets(2));
      expect(find.byType(UserAvatar, skipOffstage: false), findsNWidgets(3));
      expect(find.byType(Image, skipOffstage: false), findsNothing);

      // Simulate user saving profile photo
      await tester.runAsync(
        () => PrefService.updateUserProfile(
          name: 'Neetyam',
          profileImagePath: avatarFile.path,
        ),
      );
      await _flushIo(tester);
      await tester.pumpAndSettle();

      // Visible Home header + bottom nav avatars show FileImage, plus 1 offstage in ProfileScreen
      expect(find.byType(Image), findsNWidgets(2));
      expect(find.byType(Image, skipOffstage: false), findsNWidgets(3));
      for (final img
          in tester.widgetList<Image>(find.byType(Image, skipOffstage: false))) {
        expect(img.image, isA<FileImage>());
        expect((img.image as FileImage).file.path, avatarFile.path);
      }

      // Navigate to Profile tab and verify Profile hero + bottom nav avatar show photo and Edit Profile uses icon only
      await tester.tap(find.text('Profile'));
      await _flushIo(tester);
      await tester.pumpAndSettle();

      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.text('Neetyam'), findsOneWidget);
      expect(find.text('Edit Profile'), findsOneWidget);
      expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
      // Visible on Profile tab: Profile hero avatar + BottomNav Profile tab
      expect(find.byType(Image), findsNWidgets(2));
    });
  });
}
