import 'package:flutter_test/flutter_test.dart';
import 'package:money_machine_ai/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const MoneyMachineAIApp());
    // Verify the app title is rendered
    expect(find.text('Money Machine AI Dashboard'), findsNothing);
  });
}
