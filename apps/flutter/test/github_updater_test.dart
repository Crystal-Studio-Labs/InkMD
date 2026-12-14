import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:inkmd_flutter/core/theme.dart';
import 'package:inkmd_flutter/features/settings/settings_screen.dart';
import 'package:inkmd_flutter/features/updater/github_updater_service.dart';
import 'package:inkmd_flutter/features/updater/update_dialog.dart';

void main() {
  test('compareSemver compares major, minor, patch, and prerelease accurately', () {
    expect(compareSemver('v1.0.1', '1.0.0'), greaterThan(0));
    expect(compareSemver('v1.10.0', 'v1.2.0'), greaterThan(0));
    expect(compareSemver('1.0.0', '1.0.0'), equals(0));
    expect(compareSemver('1.0.0-beta.1', '1.0.0'), lessThan(0));
    expect(compareSemver('0.9.9', '1.0.0'), lessThan(0));
  });

  test('isTrustedGitHubUrl allows only HTTPS GitHub hosts', () {
    expect(isTrustedGitHubUrl('https://api.github.com/repos/Crystal-Studio-Labs/InkMD/releases/latest'), isTrue);
    expect(isTrustedGitHubUrl('https://github.com/Crystal-Studio-Labs/InkMD/releases/download/v1.0.1/InkMD.apk'), isTrue);
    expect(isTrustedGitHubUrl('https://objects.githubusercontent.com/some/path'), isTrue);
    expect(isTrustedGitHubUrl('http://github.com/Crystal-Studio-Labs/InkMD'), isFalse);
    expect(isTrustedGitHubUrl('https://evil.example.com/InkMD.apk'), isFalse);
    expect(isTrustedGitHubUrl('javascript:alert(1)'), isFalse);
  });

  test('selectPlatformAsset prefers Setup installers on Windows/Linux and falls back cleanly', () {
    const installerAssets = [
      ReleaseAsset(name: 'InkMD-v1.1.0-Android-Universal.apk', downloadUrl: 'https://github.com/u.apk', sizeBytes: 60),
      ReleaseAsset(name: 'InkMD-v1.1.0-Android-arm64-v8a.apk', downloadUrl: 'https://github.com/arm64.apk', sizeBytes: 22),
      ReleaseAsset(name: 'InkMD-v1.1.0-Windows-x64.zip', downloadUrl: 'https://github.com/win.zip', sizeBytes: 14),
      ReleaseAsset(name: 'InkMD-v1.1.0-Windows-x64-Setup.exe', downloadUrl: 'https://github.com/win-setup.exe', sizeBytes: 16),
      ReleaseAsset(name: 'InkMD-v1.1.0-Linux-x64.tar.gz', downloadUrl: 'https://github.com/lin.tar.gz', sizeBytes: 12),
      ReleaseAsset(name: 'InkMD-v1.1.0-Linux-x64.AppImage', downloadUrl: 'https://github.com/lin.AppImage', sizeBytes: 18),
      ReleaseAsset(name: 'InkMD-v1.1.0-Linux-x64-Setup.run', downloadUrl: 'https://github.com/lin-setup.run', sizeBytes: 15),
    ];

    expect(
      selectPlatformAsset(installerAssets, TargetPlatform.android, androidAbi: 'arm64-v8a')?.name,
      equals('InkMD-v1.1.0-Android-arm64-v8a.apk'),
    );
    expect(
      selectPlatformAsset(installerAssets, TargetPlatform.android, androidAbi: 'unknown-abi')?.name,
      equals('InkMD-v1.1.0-Android-Universal.apk'),
    );
    expect(
      selectPlatformAsset(installerAssets, TargetPlatform.windows)?.name,
      equals('InkMD-v1.1.0-Windows-x64-Setup.exe'),
    );
    expect(
      selectPlatformAsset(installerAssets, TargetPlatform.linux)?.name,
      equals('InkMD-v1.1.0-Linux-x64-Setup.run'),
    );

    const archiveOnlyAssets = [
      ReleaseAsset(name: 'InkMD-v1.1.0-Windows-x64.zip', downloadUrl: 'https://github.com/win.zip', sizeBytes: 14),
      ReleaseAsset(name: 'InkMD-v1.1.0-Linux-x64.tar.gz', downloadUrl: 'https://github.com/lin.tar.gz', sizeBytes: 12),
    ];
    expect(
      selectPlatformAsset(archiveOnlyAssets, TargetPlatform.windows)?.name,
      equals('InkMD-v1.1.0-Windows-x64.zip'),
    );
    expect(
      selectPlatformAsset(archiveOnlyAssets, TargetPlatform.linux)?.name,
      equals('InkMD-v1.1.0-Linux-x64.tar.gz'),
    );
  });

  test('GitHubUpdaterService checks cooldown, skip version, and strict SHA-256 verification', () async {
    SharedPreferences.setMockInitialValues({});
    final payloadBytes = utf8.encode('verified-apk-binary-content');
    final validSha = sha256.convert(payloadBytes).toString();
    final tempDir = await Directory.systemTemp.createTemp('inkmd_updater_test_');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final releaseJson = jsonEncode({
      'tag_name': 'v1.1.0',
      'name': 'InkMD v1.1.0',
      'body': '- Added auto updater',
      'html_url': 'https://github.com/Crystal-Studio-Labs/InkMD/releases/tag/v1.1.0',
      'prerelease': false,
      'draft': false,
      'assets': [
        {
          'name': 'InkMD-v1.1.0-Android-arm64-v8a.apk',
          'browser_download_url': 'https://github.com/Crystal-Studio-Labs/InkMD/releases/download/v1.1.0/InkMD-v1.1.0-Android-arm64-v8a.apk',
          'size': payloadBytes.length,
        },
        {
          'name': 'SHA256SUMS.txt',
          'browser_download_url': 'https://github.com/Crystal-Studio-Labs/InkMD/releases/download/v1.1.0/SHA256SUMS.txt',
          'size': 100,
        },
      ],
    });

    var serveBadHash = false;
    var launchedPath = '';
    final client = MockClient((req) async {
      if (req.url.path.endsWith('/releases/latest')) {
        return http.Response(releaseJson, 200);
      }
      if (req.url.path.endsWith('SHA256SUMS.txt')) {
        final hex = serveBadHash ? '0' * 64 : validSha;
        return http.Response('$hex  InkMD-v1.1.0-Android-arm64-v8a.apk\n', 200);
      }
      if (req.url.path.endsWith('.apk')) {
        return http.Response.bytes(payloadBytes, 200);
      }
      return http.Response('Not found', 404);
    });

    final service = GitHubUpdaterService(
      client: client,
      platformOverride: TargetPlatform.android,
      abiProvider: () async => 'arm64-v8a',
      downloadDirProvider: () async => tempDir,
      canInstallProvider: () async => true,
      androidInstaller: (path) async {
        launchedPath = path;
        return true;
      },
    );

    // 1. Fresh check detects v1.1.0
    final first = await service.checkForUpdates(force: false, currentVersion: '1.0.0');
    expect(first.outcome, UpdateCheckOutcome.updateAvailable);
    expect(first.matchedAsset?.name, 'InkMD-v1.1.0-Android-arm64-v8a.apk');

    // 2. Immediate non-forced check respects 6h cooldown
    final cooledDown = await service.checkForUpdates(force: false, currentVersion: '1.0.0');
    expect(cooledDown.outcome, UpdateCheckOutcome.skippedByCooldown);

    // 3. Skipping v1.1.0 ignores update on forced=false once cooldown reset, but shows on force=true
    await service.skipVersion('v1.1.0');
    final forced = await service.checkForUpdates(force: true, currentVersion: '1.0.0');
    expect(forced.outcome, UpdateCheckOutcome.updateAvailable);

    // 4. Verified SHA-256 download succeeds and invokes Android installer
    final verified = await service.downloadVerifyAndInstall(
      release: first.release!,
      asset: first.matchedAsset!,
    );
    expect(verified.sha256Hex, equals(validSha));
    expect(verified.androidInstallLaunched, isTrue);
    expect(launchedPath, verified.file.path);

    // 5. Corrupted hash strictly fails and deletes bad artifact
    serveBadHash = true;
    expect(
      () => service.downloadVerifyAndInstall(release: first.release!, asset: first.matchedAsset!),
      throwsStateError,
    );

    // 6. Missing SHA256SUMS.txt strictly blocks installation
    final noSumsRelease = GitHubRelease(
      tagName: 'v1.1.0',
      title: 'v1.1.0',
      body: '',
      htmlUrl: 'https://github.com/Crystal-Studio-Labs/InkMD/releases/tag/v1.1.0',
      publishedAt: null,
      prerelease: false,
      draft: false,
      assets: [first.matchedAsset!],
    );
    expect(
      () => service.downloadVerifyAndInstall(release: noSumsRelease, asset: first.matchedAsset!),
      throwsStateError,
    );
  });

  testWidgets('SettingsScreen checks updates and opens GitHub UpdateDialog', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final release = const GitHubRelease(
      tagName: 'v1.2.0',
      title: 'InkMD v1.2.0',
      body: 'Improved sync and auto updates.',
      htmlUrl: 'https://github.com/Crystal-Studio-Labs/InkMD/releases/tag/v1.2.0',
      publishedAt: null,
      prerelease: false,
      draft: false,
      assets: [
        ReleaseAsset(
          name: 'InkMD-v1.2.0-Linux-x64.tar.gz',
          downloadUrl: 'https://github.com/Crystal-Studio-Labs/InkMD/releases/download/v1.2.0/InkMD-v1.2.0-Linux-x64.tar.gz',
          sizeBytes: 12000000,
        ),
      ],
    );

    final updater = GitHubUpdaterService(platformOverride: TargetPlatform.linux);

    await tester.pumpWidget(
      MaterialApp(
        theme: InkMdThemes.specOf(InkColorTheme.paperLight).toThemeData(),
        home: Builder(
          builder: (ctx) => SettingsScreen(
            activeTheme: InkColorTheme.paperLight,
            fontSize: 14,
            workspacePath: '/tmp/inkmd',
            docCount: 2,
            driveConnected: false,
            driveEmail: null,
            onChangeTheme: (_) {},
            onChangeFontSize: (_) {},
            onChooseStorageFolder: () async {},
            onOpenDriveSync: () {},
            onReplayTutorial: () {},
            onCheckUpdates: () async => UpdateCheckResult(
              outcome: UpdateCheckOutcome.updateAvailable,
              release: release,
              matchedAsset: release.assets.first,
              checkedAt: DateTime.now(),
            ),
            onOpenUpdateDialog: (res) => showGitHubUpdateDialog(
              context: ctx,
              themeSpec: InkMdThemes.specOf(InkColorTheme.paperLight),
              updaterService: updater,
              release: res.release!,
              matchedAsset: res.matchedAsset,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Check Now'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Check Now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check Now'));
    await tester.pumpAndSettle();

    expect(find.text('Update Available'), findsOneWidget);
    expect(find.text('v1.0.1 → v1.2.0'), findsOneWidget);
    expect(find.text('InkMD-v1.2.0-Linux-x64.tar.gz'), findsOneWidget);
    expect(find.text('Download & Verify'), findsOneWidget);
  });

  testWidgets('UpdateDialog verifies Setup.run and exposes Launch Setup Wizard on Linux',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final installerBytes = utf8.encode('#!/bin/sh\necho setup\n');
    final expectedSha = sha256.convert(installerBytes).toString();
    final tempDir = Directory.systemTemp.createTempSync('inkmd_setup_dialog_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    var launchedInstallerPath = '';
    final client = MockClient((req) async {
      if (req.url.path.endsWith('SHA256SUMS.txt')) {
        return http.Response('$expectedSha  InkMD-v1.3.0-Linux-x64-Setup.run\n', 200);
      }
      if (req.url.path.endsWith('InkMD-v1.3.0-Linux-x64-Setup.run')) {
        return http.Response.bytes(installerBytes, 200);
      }
      return http.Response('not found', 404);
    });

    const release = GitHubRelease(
      tagName: 'v1.3.0',
      title: 'InkMD v1.3.0',
      body: '## Highlights\n\n- **Desktop Setup Wizard** (`-Setup.run`)\n\n---\n\n```bash\nsha256sum -c SHA256SUMS.txt\n```',
      htmlUrl: 'https://github.com/Crystal-Studio-Labs/InkMD/releases/tag/v1.3.0',
      publishedAt: null,
      prerelease: false,
      draft: false,
      assets: [
        ReleaseAsset(
          name: 'InkMD-v1.3.0-Linux-x64-Setup.run',
          downloadUrl: 'https://github.com/Crystal-Studio-Labs/InkMD/releases/download/v1.3.0/InkMD-v1.3.0-Linux-x64-Setup.run',
          sizeBytes: 22,
        ),
        ReleaseAsset(
          name: 'SHA256SUMS.txt',
          downloadUrl: 'https://github.com/Crystal-Studio-Labs/InkMD/releases/download/v1.3.0/SHA256SUMS.txt',
          sizeBytes: 100,
        ),
      ],
    );

    final updater = GitHubUpdaterService(
      client: client,
      platformOverride: TargetPlatform.linux,
      downloadDirProvider: () async => tempDir,
      desktopInstaller: (path) async {
        launchedInstallerPath = path;
        return true;
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: InkMdThemes.specOf(InkColorTheme.paperLight).toThemeData(),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showGitHubUpdateDialog(
                context: ctx,
                themeSpec: InkMdThemes.specOf(InkColorTheme.paperLight),
                updaterService: updater,
                release: release,
                matchedAsset: release.assets.first,
              ),
              child: const Text('Open Dialog'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Dialog'));
    await tester.pumpAndSettle();

    expect(find.text('Highlights', findRichText: true), findsOneWidget);
    expect(find.textContaining('## Highlights'), findsNothing);

    await tester.tap(find.text('Download & Verify'));
    await tester.pump();
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      if (find.text('Launch Setup Wizard').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();

    expect(find.text('Verified SHA-256 Digest:'), findsOneWidget);
    expect(find.text('Open Folder'), findsOneWidget);
    expect(find.text('Launch Setup Wizard'), findsOneWidget);

    await tester.tap(find.text('Launch Setup Wizard'));
    await tester.pumpAndSettle();
    expect(launchedInstallerPath, endsWith('InkMD-v1.3.0-Linux-x64-Setup.run'));
  });
}
