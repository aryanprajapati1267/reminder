import 'package:flutter_test/flutter_test.dart';
import 'package:reminder/main.dart';

void main() {
  testWidgets('Smart Reminder app smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const SmartReminderApp());
    expect(find.text('Smart Reminder'), findsOneWidget);
  });
}
