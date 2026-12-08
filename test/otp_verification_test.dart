import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reminder/Screens/otp_verification.dart';
import 'package:reminder/utils/shared_pref_util.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefUtil.init();
  });

  testWidgets('OTP Verification Screen renders boxes and enters digits correctly', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: OtpVerificationScreen(
          email: 'test@example.com',
          purpose: 'signup',
        ),
      ),
    );
    await tester.pump();

    // Verify email is displayed in pill
    expect(find.text('test@example.com'), findsOneWidget);

    // Verify 6 box containers are present
    expect(find.byType(TextField), findsOneWidget);

    // Enter 123456 into the OTP input field
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump();

    // Verify each digit is rendered in the UI
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('6'), findsOneWidget);
  });
}
