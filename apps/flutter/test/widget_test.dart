import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:inkmd_flutter/app/inkmd_app.dart';
import 'package:inkmd_flutter/features/onboarding/splash_screen.dart';
import 'package:inkmd_flutter/features/onboarding/welcome_tutorial.dart';

void main() {
  testWidgets('SplashScreen displays InkMD and Crystal Studio Labs', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const InkMdApp(),
    );

    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.text('Crystal Studio Labs'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();

    expect(find.byType(WelcomeTutorialScreen), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.text('INK'), findsOneWidget);
    expect(find.text('MD'), findsOneWidget);
  });

  testWidgets('InkMdApp skips splash and renders workspace directly when requested',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'inkmd_onboarding_done': true});
    await tester.pumpWidget(const InkMdApp(skipSplash: true));
    await tester.pumpAndSettle();

    expect(find.text('INK'), findsOneWidget);
    expect(find.text('MD'), findsOneWidget);
  });
}
