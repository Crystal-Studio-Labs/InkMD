import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:inkmd_flutter/app/inkmd_app.dart';
import 'package:inkmd_flutter/features/onboarding/splash_screen.dart';
import 'package:inkmd_flutter/features/onboarding/welcome_tutorial.dart';
import 'package:inkmd_flutter/features/settings/settings_screen.dart';
import 'package:inkmd_flutter/features/vault/local_vault_service.dart';

void main() {
  testWidgets('SplashScreen defaults to white Paper Light with Developed By Crystal Studio Labs',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const InkMdApp(
        vaultService: LocalVaultService(enableDiskIo: false),
        enableUpdateCheck: false,
      ),
    );

    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.text('Modern Markdown Editor'), findsOneWidget);
    expect(find.text('Developed By'), findsOneWidget);
    expect(find.text('Crystal Studio Labs'), findsOneWidget);

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, const Color(0xFFFFFFFF));

    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pumpAndSettle();

    expect(find.byType(WelcomeTutorialScreen), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.text('INK'), findsOneWidget);
    expect(find.text('MD'), findsOneWidget);
  });

  testWidgets('Workspace creates/deletes notes and opens Settings & About',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'inkmd_onboarding_done': true});
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const InkMdApp(
        skipSplash: true,
        vaultService: LocalVaultService(enableDiskIo: false),
        enableUpdateCheck: false,
      ),
    );
    await tester.pumpAndSettle();

    // Open Drawer and create a second note, then delete it cleanly
    final scaffoldState = tester.state<ScaffoldState>(find.byType(Scaffold));
    scaffoldState.openDrawer();
    await tester.pumpAndSettle();

    expect(find.text('VAULT (1)'), findsOneWidget);
    await tester.tap(find.byTooltip('New Note'));
    await tester.pumpAndSettle();

    scaffoldState.openDrawer();
    await tester.pumpAndSettle();
    expect(find.text('VAULT (2)'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    if (!scaffoldState.isDrawerOpen) {
      scaffoldState.openDrawer();
      await tester.pumpAndSettle();
    }
    expect(find.text('VAULT (1)'), findsOneWidget);

    // Open Settings & About
    await tester.tap(find.text('Settings & About'));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('Paper Light'), findsOneWidget);
    expect(find.text('Midnight Dark'), findsOneWidget);
    expect(find.text('Nordic Slate'), findsOneWidget);
    expect(find.text('Sepia Warm'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Developed By Crystal Studio Labs'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Developed By Crystal Studio Labs'), findsOneWidget);
  });

  testWidgets('InkMdApp opens passed markdown file argument directly skipping splash',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'inkmd_onboarding_done': false});
    final tempDir = Directory.systemTemp.createTempSync('inkmd_cli_open_');
    final sampleMd = File('${tempDir.path}${Platform.pathSeparator}release-notes.md');
    sampleMd.writeAsStringSync('# External File\n\nOpened straight from CLI argument.\n');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    await tester.pumpWidget(
      InkMdApp(
        initialFilePath: sampleMd.path,
        vaultService: const LocalVaultService(enableDiskIo: false),
        enableUpdateCheck: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SplashScreen), findsNothing);
    expect(find.text('release-notes'), findsWidgets);
    expect(find.textContaining('Opened straight from CLI argument.'), findsWidgets);
  });
}
