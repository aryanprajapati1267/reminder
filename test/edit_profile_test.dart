// ignore_for_file: depend_on_referenced_packages, deprecated_member_use

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reminder/services/pref_service.dart';
import 'package:reminder/utils/shared_pref_util.dart';
import 'package:reminder/Screens/edit_profile.dart';

class MockImagePickerPlatform extends ImagePickerPlatform {
  ImageSource? lastSource;
  XFile? fileToReturn;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    lastSource = source;
    return fileToReturn;
  }

  @override
  Future<XFile?> getImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
  }) async {
    lastSource = source;
    return fileToReturn;
  }
}

void main() {
  late MockImagePickerPlatform mockPicker;
  late File tempTestFile;
  late Directory tempDir;

  setUpAll(() async {
    tempDir = Directory.systemTemp.createTempSync('edit_profile_test_');
    tempTestFile = File('${tempDir.path}/test_avatar.jpg');
    await tempTestFile.writeAsBytes([0, 1, 2, 3]);

    const MethodChannel('plugins.flutter.io/path_provider')
        .setMockMethodCallHandler((MethodCall methodCall) async {
      return tempDir.path;
    });
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefUtil.init();

    mockPicker = MockImagePickerPlatform();
    ImagePickerPlatform.instance = mockPicker;

    await PrefService.registerUser(
      name: 'Alex Morgan',
      email: 'alex.morgan@example.com',
      password: 'OldSecret1',
    );
    await PrefService.saveUserSession(
      email: 'alex.morgan@example.com',
      name: 'Alex Morgan',
      userId: 'test-user-123',
    );
  });

  group('Edit Profile Screen Verification', () {
    testWidgets('1. Displays initial avatar placeholder when no photo selected', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: EditProfileScreen()));
      await tester.pumpAndSettle();

      expect(find.text('AM'), findsOneWidget);
      final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
      expect(avatar.backgroundImage, isNull);
    });

    testWidgets('2. Email field is read-only and non-editable', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: EditProfileScreen()));
      await tester.pumpAndSettle();

      final emailFinder = find.widgetWithText(TextField, 'alex.morgan@example.com');
      expect(emailFinder, findsOneWidget);

      final emailTextField = tester.widget<TextField>(emailFinder);
      expect(emailTextField.readOnly, isTrue);
      expect(emailTextField.enableInteractiveSelection, isFalse);
      expect(emailTextField.canRequestFocus, isFalse);
    });

    testWidgets('3. Tapping camera icon opens gallery only and displays selected image immediately', (tester) async {
      mockPicker.fileToReturn = XFile(tempTestFile.path);

      await tester.pumpWidget(const MaterialApp(home: EditProfileScreen()));
      await tester.pumpAndSettle();

      // Tap camera icon
      final cameraIcon = find.byIcon(Icons.camera_alt_rounded);
      expect(cameraIcon, findsOneWidget);
      await tester.tap(cameraIcon);
      await tester.pumpAndSettle();

      // Verify gallery only was opened (ImageSource.gallery)
      expect(mockPicker.lastSource, equals(ImageSource.gallery));

      // Verify the image is immediately displayed in the avatar
      final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
      expect(avatar.backgroundImage, isNotNull);
      expect(avatar.backgroundImage, isA<FileImage>());
      expect(find.text('AM'), findsNothing);
    });

    testWidgets('4. Cancelling the gallery picker does not crash or erase existing image', (tester) async {
      // First select an image
      mockPicker.fileToReturn = XFile(tempTestFile.path);

      await tester.pumpWidget(const MaterialApp(home: EditProfileScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.camera_alt_rounded));
      await tester.pumpAndSettle();

      expect(tester.widget<CircleAvatar>(find.byType(CircleAvatar)).backgroundImage, isNotNull);

      // Now set mock picker to return null (cancelled)
      mockPicker.fileToReturn = null;
      await tester.tap(find.byIcon(Icons.camera_alt_rounded));
      await tester.pumpAndSettle();

      // Image should still be present, no crash
      expect(tester.widget<CircleAvatar>(find.byType(CircleAvatar)).backgroundImage, isNotNull);
    });

    testWidgets('5. Save Changes updates full name and image path without changing email', (tester) async {
      mockPicker.fileToReturn = XFile(tempTestFile.path);

      await tester.pumpWidget(const MaterialApp(home: EditProfileScreen()));
      await tester.pumpAndSettle();

      // Pick image
      await tester.tap(find.byIcon(Icons.camera_alt_rounded));
      await tester.pumpAndSettle();

      // Change name to Taylor Swift
      final nameFinder = find.widgetWithText(TextField, 'Alex Morgan');
      await tester.enterText(nameFinder, 'Taylor Swift');
      await tester.pumpAndSettle();

      // Tap Save Changes
      await tester.tap(find.text('Save Changes'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Success message shown
      expect(find.text('Profile updated successfully'), findsOneWidget);

      await tester.pumpAndSettle();

      // Verify user session
      expect(await PrefService.getUserName(), equals('Taylor Swift'));
      expect(await PrefService.getUserEmail(), equals('alex.morgan@example.com')); // Unchanged!
      expect(await PrefService.getProfileImagePath(), isNotNull);
    });

    testWidgets('6. Image path persists across logout and login to the same account', (tester) async {
      await PrefService.saveProfileImagePath(tempTestFile.path, email: 'alex.morgan@example.com');
      expect(await PrefService.getProfileImagePath('alex.morgan@example.com'), equals(tempTestFile.path));

      // Logout
      await PrefService.logout();
      expect(await PrefService.isLoggedIn(), isFalse);

      // Re-login to the same account
      await PrefService.saveUserSession(
        email: 'alex.morgan@example.com',
        name: 'Alex Morgan',
        userId: 'test-user-123',
      );

      // Profile image is restored!
      expect(await PrefService.getProfileImagePath(), equals(tempTestFile.path));

      // Login to a different account does not leak Alex's photo
      await PrefService.logout();
      await PrefService.saveUserSession(
        email: 'other.user@example.com',
        name: 'Other User',
        userId: 'test-user-456',
      );
      expect(await PrefService.getProfileImagePath('other.user@example.com'), isNull);
    });
  });
}
