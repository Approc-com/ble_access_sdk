import 'package:ble_access_example/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('example app builds', (tester) async {
    // main() not called — smoke test widget tree only
    await tester.pumpWidget(const ExampleApp());
    await tester.pump();
    expect(find.text('BLE Access'), findsOneWidget);
    expect(find.text('Open door'), findsOneWidget);
  });
}
