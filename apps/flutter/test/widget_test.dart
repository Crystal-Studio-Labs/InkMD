import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkmd_flutter/app/inkmd_app.dart';
import 'package:inkmd_flutter/core/app_info.dart';
import 'package:inkmd_flutter/core/changelog_data.dart';
import 'package:inkmd_flutter/core/theme.dart';
import 'package:inkmd_flutter/features/about/about_screen.dart';
import 'package:inkmd_flutter/features/onboarding/splash_screen.dart';
import 'package:inkmd_flutter/features/onboarding/welcome_tutorial.dart';
import 'package:inkmd_flutter/features/settings/settings_screen.dart';
import 'package:inkmd_flutter/features/vault/local_vault_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
      'InkMdThemes ships 9 themes (4 light + 5 dark), resolves Follow System, migrates sepia, and ships v1.0.4 changelog',
      () {
    expect(InkAppInfo.version, '1.0.4');
    expect(InkAppInfo.buildNumber, 5);

    expect(InkMdThemes.defaultTheme, InkColorTheme.paperLight);
    expect(InkMdThemes.all, hasLength(9));

    final lightThemes = InkMdThemes.lightThemes;
    expect(lightThemes, hasLength(4));
    expect(
      lightThemes.map((t) => t.id).toList(),
      equals([
        InkColorTheme.paperLight,
        InkColorTheme.warmCream,
        InkColorTheme.solarizedLight,
        InkColorTheme.nordLight,
      ]),
    );
    expect(lightThemes.first.background, const Color(0xFFFFFFFF));
    expect(lightThemes.first.accent, const Color(0xFFEA580C));

    final darkThemes = InkMdThemes.darkThemes;
    expect(darkThemes, hasLength(5));
    expect(
      darkThemes.map((t) => (t.id, t.background, t.accent)).toList(),
      equals([
        (
          InkColorTheme.midnightDark,
          const Color(0xFF121212),
          const Color(0xFFF97316),
        ),
        (
          InkColorTheme.nordicSlate,
          const Color(0xFF0F172A),
          const Color(0xFF38BDF8),
        ),
        (
          InkColorTheme.obsidianAmoled,
          const Color(0xFF000000),
          const Color(0xFFA855F7),
        ),
        (
          InkColorTheme.forestPine,
          const Color(0xFF0B1914),
          const Color(0xFF10B981),
        ),
        (
          InkColorTheme.tokyoDusk,
          const Color(0xFF16161E),
          const Color(0xFFF43F5E),
        ),
      ]),
    );

    expect(
      InkMdThemes.resolveTheme(
        InkColorTheme.paperLight,
        true,
        Brightness.dark,
      ),
      InkColorTheme.midnightDark,
    );
    expect(
      InkMdThemes.resolveTheme(
        InkColorTheme.obsidianAmoled,
        true,
        Brightness.light,
      ),
      InkColorTheme.paperLight,
    );
    expect(
      InkMdThemes.resolveTheme(
        InkColorTheme.nordLight,
        false,
        Brightness.dark,
      ),
      InkColorTheme.nordLight,
    );

    expect(InkMdThemes.fromKey('sepia'), InkColorTheme.paperLight);
    expect(InkMdThemes.fromKey('unknown'), InkColorTheme.paperLight);
    expect(InkMdThemes.fromKey(null), InkColorTheme.paperLight);
    for (final spec in InkMdThemes.all) {
      expect(InkMdThemes.fromKey(spec.key), spec.id);
    }

    expect(
      ChangelogData.entries.map((e) => e.version).toList(),
      equals(['v1.0.4', 'v1.0.3', 'v1.0.2', 'v1.0.1', 'v1.0.0']),
    );
    for (final entry in ChangelogData.entries) {
      expect(entry.items, isNotEmpty);
    }
  });

  testWidgets(
      'SplashScreen defaults to Paper Light and flows through 4-step Welcome Intro with Light/Dark theme tabs',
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

    final splashScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(splashScaffold.backgroundColor, const Color(0xFFFFFFFF));

    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pumpAndSettle();

    // Step 1: Welcome to InkMD
    expect(find.byType(WelcomeTutorialScreen), findsOneWidget);
    expect(find.text('Step 1 / 4'), findsOneWidget);
    expect(find.text('Welcome to InkMD'), findsOneWidget);
    expect(find.textContaining('Crystal Studio Labs'), findsWidgets);

    // Step 2: Choose Your Theme (Light 4 + Dark 5 tabs + Follow System)
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Step 2 / 4'), findsOneWidget);
    expect(find.text('Choose Your Theme'), findsOneWidget);
    expect(find.text('Follow System'), findsOneWidget);
    expect(find.text('Light (4)'), findsOneWidget);
    expect(find.text('Dark (5)'), findsOneWidget);

    for (final spec in InkMdThemes.lightThemes) {
      expect(find.text(spec.label), findsOneWidget);
    }

    await tester.tap(find.text('Dark (5)'));
    await tester.pumpAndSettle();
    for (final spec in InkMdThemes.darkThemes) {
      expect(find.text(spec.label), findsOneWidget);
    }

    await tester.ensureVisible(find.text('Obsidian AMOLED'));
    await tester.tap(find.text('Obsidian AMOLED'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      const Color(0xFF000000),
    );

    await tester.tap(find.text('Light (4)'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Paper Light'));
    await tester.tap(find.text('Paper Light'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      const Color(0xFFFFFFFF),
    );

    // Step 3: Offline Vault & Storage
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Step 3 / 4'), findsOneWidget);
    expect(find.text('Offline Vault & Storage'), findsOneWidget);
    expect(find.text('Memory Vault (Test)'), findsOneWidget);
    expect(find.text('Choose Folder'), findsOneWidget);

    // Step 4: Optional Google Drive Sync + Start Writing CTA
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Step 4 / 4'), findsOneWidget);
    expect(find.text('Optional Google Drive Sync'), findsOneWidget);
    expect(find.textContaining('drive.file'), findsWidgets);
    expect(find.text('Start Writing'), findsOneWidget);

    await tester.tap(find.text('Start Writing'));
    await tester.pumpAndSettle();

    expect(find.text('INK'), findsOneWidget);
    expect(find.text('MD'), findsOneWidget);
  });

  testWidgets(
      'Workspace has zero manual update buttons, collapsible sidebars, Notifications section, and clean AboutScreen',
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

    // Desktop Vault sidebar visible by default
    expect(find.text('VAULT (1)'), findsOneWidget);
    await tester.tap(find.byTooltip('New Note'));
    await tester.pumpAndSettle();
    expect(find.text('VAULT (2)'), findsOneWidget);

    // Delete newly created note cleanly
    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('VAULT (1)'), findsOneWidget);

    // Toggle Outline sidebar
    await tester.tap(find.byTooltip('Toggle Outline Sidebar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('OUTLINE ('), findsOneWidget);

    // Open SettingsScreen from top bar
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('About InkMD'), findsNothing);
    expect(find.text('Updates'), findsNothing);
    expect(find.text('Check Now'), findsNothing);
    expect(find.text('Follow System'), findsOneWidget);
    expect(find.text('Light (4)'), findsOneWidget);
    expect(find.text('Dark (5)'), findsOneWidget);
    expect(find.text('Paper Light'), findsOneWidget);
    expect(find.text('Warm Cream'), findsOneWidget);
    expect(find.text('Solarized Light'), findsOneWidget);
    expect(find.text('Nord Light'), findsOneWidget);

    await tester.tap(find.text('Dark (5)'));
    await tester.pumpAndSettle();
    expect(find.text('Midnight Dark'), findsOneWidget);
    expect(find.text('Nordic Slate'), findsOneWidget);
    expect(find.text('Obsidian AMOLED'), findsOneWidget);
    expect(find.text('Forest Pine'), findsOneWidget);
    expect(find.text('Tokyo Dusk'), findsOneWidget);

    // Editor section has Line Height slider
    await tester.tap(find.text('Editor'));
    await tester.pumpAndSettle();
    expect(find.text('Editor Font Size'), findsOneWidget);
    expect(find.text('Line Height'), findsOneWidget);

    // Storage & Sync shows passive auto-update status (zero manual buttons)
    await tester.tap(find.text('Storage & Sync'));
    await tester.pumpAndSettle();
    expect(find.text('Background Updates'), findsOneWidget);
    expect(find.textContaining('Auto-updates enabled'), findsOneWidget);
    expect(find.text('Check Now'), findsNothing);
    expect(find.text('Update'), findsNothing);

    // Notifications section with 3 toggles
    await tester.tap(find.text('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Drive sync notifications'), findsOneWidget);
    expect(find.text('App update notifications'), findsOneWidget);
    expect(find.text('Desktop/OS system alerts'), findsOneWidget);

    // Changelog section
    await tester.tap(find.text('Changelog'));
    await tester.pumpAndSettle();
    expect(find.text('v1.0.4'), findsOneWidget);
    expect(find.text('v1.0.3'), findsOneWidget);
    expect(find.text('v1.0.2'), findsOneWidget);

    // Navigate back and open AboutScreen
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('About InkMD'));
    await tester.pumpAndSettle();

    expect(find.byType(AboutScreen), findsOneWidget);
    expect(find.text('v${InkAppInfo.version}'), findsOneWidget);
    expect(find.text('Build ${InkAppInfo.buildNumber}'), findsOneWidget);
    expect(find.text('Developed By Crystal Studio Labs'), findsOneWidget);
    expect(find.text('Auto-updates enabled'), findsOneWidget);
    expect(find.text('Check Updates'), findsNothing);
    expect(find.text('Check Now'), findsNothing);
    expect(find.text('Replay Welcome Intro'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('PRIVACY & SECURITY ARCHITECTURE'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('PRIVACY & SECURITY ARCHITECTURE'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Security Policy'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Web App'), findsOneWidget);
    expect(find.text('GitHub'), findsOneWidget);
    expect(find.text('Releases'), findsOneWidget);
    expect(find.text('PolyForm Noncommercial 1.0.0'), findsOneWidget);
    expect(find.text('Security Policy'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Replay Welcome Intro'),
      -250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Replay Welcome Intro'));
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeTutorialScreen), findsOneWidget);
  });

  testWidgets(
      'SettingsScreen uses mobile segmented tabs (<720px) for Settings and Changelog',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(420, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: InkMdThemes.specOf(InkColorTheme.paperLight).toThemeData(),
        home: SettingsScreen(
          activeTheme: InkColorTheme.paperLight,
          fontSize: 14,
          workspacePath: '/tmp/inkmd',
          docCount: 1,
          driveConnected: false,
          driveEmail: null,
          onChangeTheme: (_) {},
          onChangeFontSize: (_) {},
          onChooseStorageFolder: () async => null,
          onOpenDriveSync: () {},
          onReplayTutorial: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('About InkMD'), findsNothing);
    expect(find.text('Paper Light'), findsOneWidget);
    expect(find.text('Check Now'), findsNothing);
    expect(find.text('Changelog'), findsOneWidget);

    await tester.tap(find.text('Changelog'));
    await tester.pumpAndSettle();
    expect(find.text('v1.0.4'), findsOneWidget);
    expect(find.text('v1.0.0'), findsOneWidget);
  });

  testWidgets(
      'InkMdApp opens passed markdown file argument directly skipping splash',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'inkmd_onboarding_done': false});
    final tempDir = Directory.systemTemp.createTempSync('inkmd_cli_open_');
    final sampleMd =
        File('${tempDir.path}${Platform.pathSeparator}release-notes.md');
    sampleMd.writeAsStringSync(
      '# External File\n\nOpened straight from CLI argument.\n',
    );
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
    for (var i = 0; i < 20; i++) {
      await tester.pump();
      if (find.text('release-notes').evaluate().isNotEmpty) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
    }
    await tester.pumpAndSettle();

    expect(find.byType(SplashScreen), findsNothing);
    expect(find.text('release-notes'), findsWidgets);
    expect(
      find.textContaining('Opened straight from CLI argument.'),
      findsWidgets,
    );
  });

  testWidgets(
      'Save button prompts for untitled smart save and Auto-Save toggle tracks unsaved edits',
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

    expect(find.text('Auto-Save: On'), findsOneWidget);
    expect(find.byTooltip('Save Note (Ctrl+S)'), findsOneWidget);

    await tester.tap(find.text('Auto-Save: On'));
    await tester.pumpAndSettle();
    expect(find.text('Auto-Save: Off'), findsOneWidget);

    final editorField = find.byWidgetPredicate(
      (w) => w is TextField && w.maxLines == null,
    );
    await tester.enterText(editorField, '# Manual Save Draft\n\nHello');
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('Unsaved'), findsOneWidget);

    // Manual save on untitled note opens smart-save dialog pre-filled with slug
    await tester.tap(find.byTooltip('Save Note (Ctrl+S)'));
    await tester.pumpAndSettle();
    expect(find.text('Save Note'), findsOneWidget);
    expect(find.text('manual-save-draft'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unsaved'), findsNothing);
    expect(find.textContaining('Saved manual-save-draft.md'), findsOneWidget);
  });
}
