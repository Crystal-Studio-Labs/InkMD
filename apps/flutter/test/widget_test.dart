import 'package:flutter_test/flutter_test.dart';
import 'package:inkmd_flutter/main.dart';

void main() {
  testWidgets('InkMD renders editor shell', (WidgetTester tester) async {
    await tester.pumpWidget(const InkMdApp());
    await tester.pumpAndSettle();

    expect(find.text('INK'), findsOneWidget);
    expect(find.text('MD'), findsOneWidget);
  });
}
