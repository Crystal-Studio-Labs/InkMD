import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:inkmd_flutter/app/inkmd_app.dart';

void main() {
  testWidgets('InkMD renders editor shell', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const InkMdApp());
    await tester.pumpAndSettle();

    expect(find.text('INK'), findsOneWidget);
    expect(find.text('MD'), findsOneWidget);
  });
}
