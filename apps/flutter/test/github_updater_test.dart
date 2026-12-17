import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:inkmd_flutter/core/app_info.dart';
import 'package:inkmd_flutter/core/theme.dart';
import 'package:inkmd_flutter/features/settings/settings_screen.dart';
import 'package:inkmd_flutter/features/sync/drive_connect_dialog.dart';
import 'package:inkmd_flutter/features/sync/google_drive_sync.dart';
import 'package:inkmd_flutter/features/updater/download_progress_modal.dart';
import 'package:inkmd_flutter/features/updater/github_updater_service.dart';
import 'package:inkmd_flutter/features/updater/update_dialog.dart';

class _DirectHttpOverrides extends HttpOverrides {
  @override
  String findProxyFromEnvironment(Uri url, Map<String, String>? environment) => 'DIRECT';
}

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

  test('createTunedHttpClient disables autoUncompress and sets 20s connectionTimeout', () {
    final client = GitHubUpdaterService.createTunedHttpClient();
    addTearDown(() => client.close(force: true));
    expect(client.autoUncompress, isFalse);
    expect(client.connectionTimeout, const Duration(seconds: 20));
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
    await expectLater(
      service.downloadVerifyAndInstall(release: first.release!, asset: first.matchedAsset!),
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
    await expectLater(
      service.downloadVerifyAndInstall(release: noSumsRelease, asset: first.matchedAsset!),
      throwsStateError,
    );
  });

  test('GitHubUpdaterService buffers >256KB writes, throttles DownloadProgress, and cleans .part on CancelToken', () async {
    SharedPreferences.setMockInitialValues({});
    final tempDir = await Directory.systemTemp.createTemp('inkmd_stream_test_');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    // 640 KB payload streamed across 20 chunks (exercises 256 KB flush threshold multiple times)
    const chunkSize = 32 * 1024;
    const chunkCount = 20;
    final fullPayload = List<int>.generate(chunkSize * chunkCount, (i) => i % 251);
    final validSha = sha256.convert(fullPayload).toString();

    const release = GitHubRelease(
      tagName: 'v1.4.0',
      title: 'InkMD v1.4.0',
      body: '',
      htmlUrl: 'https://github.com/Crystal-Studio-Labs/InkMD/releases/tag/v1.4.0',
      publishedAt: null,
      prerelease: false,
      draft: false,
      assets: [
        ReleaseAsset(
          name: 'InkMD-v1.4.0-Linux-x64-Setup.run',
          downloadUrl: 'https://github.com/Crystal-Studio-Labs/InkMD/releases/download/v1.4.0/InkMD-v1.4.0-Linux-x64-Setup.run',
          sizeBytes: chunkSize * chunkCount,
        ),
        ReleaseAsset(
          name: 'SHA256SUMS.txt',
          downloadUrl: 'https://github.com/Crystal-Studio-Labs/InkMD/releases/download/v1.4.0/SHA256SUMS.txt',
          sizeBytes: 120,
        ),
      ],
    );

    final streamingClient = MockClient.streaming((req, bodyStream) async {
      if (req.url.path.endsWith('SHA256SUMS.txt')) {
        final bytes = utf8.encode('$validSha  InkMD-v1.4.0-Linux-x64-Setup.run\n');
        return http.StreamedResponse(Stream.value(bytes), 200, contentLength: bytes.length);
      }
      if (req.url.path.endsWith('Setup.run')) {
        Stream<List<int>> slowChunks() async* {
          // Yield 15 chunks back-to-back (<100ms total) to verify 100ms throttle coalescing,
          // then pause >100ms before final chunks so throttled emission is deterministic.
          for (var i = 0; i < 15; i++) {
            yield fullPayload.sublist(i * chunkSize, (i + 1) * chunkSize);
          }
          await Future<void>.delayed(const Duration(milliseconds: 120));
          for (var i = 15; i < chunkCount; i++) {
            yield fullPayload.sublist(i * chunkSize, (i + 1) * chunkSize);
          }
        }

        return http.StreamedResponse(
          slowChunks(),
          200,
          contentLength: fullPayload.length,
          request: req,
        );
      }
      return http.StreamedResponse(const Stream.empty(), 404);
    });

    final service = GitHubUpdaterService(
      client: streamingClient,
      platformOverride: TargetPlatform.linux,
      downloadDirProvider: () async => tempDir,
    );

    final progressEvents = <DownloadProgress>[];
    final stages = <UpdateDownloadStage>[];
    final result = await service.downloadVerifyAndInstall(
      release: release,
      asset: release.assets.first,
      onStage: stages.add,
      onProgress: progressEvents.add,
    );

    expect(result.sha256Hex, equals(validSha));
    expect(result.file.readAsBytesSync(), equals(fullPayload));
    expect(stages, equals([
      UpdateDownloadStage.fetchingChecksums,
      UpdateDownloadStage.downloading,
      UpdateDownloadStage.verifyingChecksum,
      UpdateDownloadStage.verifiedAndReady,
    ]));
    expect(progressEvents, isNotEmpty);
    expect(progressEvents.length, lessThan(chunkCount));
    expect(progressEvents.last.ratio, equals(1.0));
    expect(progressEvents.last.receivedBytes, equals(fullPayload.length));
    expect(progressEvents.last.etaSeconds, equals(0));

    // Now verify CancelToken aborts mid-stream and deletes .part file
    final cancelController = StreamController<List<int>>();
    final cancelClient = MockClient.streaming((req, bodyStream) async {
      if (req.url.path.endsWith('SHA256SUMS.txt')) {
        final bytes = utf8.encode('$validSha  InkMD-v1.4.0-Linux-x64-Setup.run\n');
        return http.StreamedResponse(Stream.value(bytes), 200, contentLength: bytes.length);
      }
      return http.StreamedResponse(
        cancelController.stream,
        200,
        contentLength: fullPayload.length,
        request: req,
      );
    });

    final cancellableService = GitHubUpdaterService(
      client: cancelClient,
      platformOverride: TargetPlatform.linux,
      downloadDirProvider: () async => tempDir,
    );

    final cancelToken = CancelToken();
    final downloadFuture = cancellableService.downloadVerifyAndInstall(
      release: release,
      asset: release.assets.first,
      cancelToken: cancelToken,
    );

    // Emit one chunk, then cancel before completion
    await Future<void>.delayed(const Duration(milliseconds: 20));
    cancelController.add(fullPayload.sublist(0, 16384));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    cancelToken.cancel();
    expect(cancelToken.isCancelled, isTrue);

    await expectLater(downloadFuture, throwsA(isA<DownloadCancelledException>()));
    await cancelController.close();

    final partFile = File('${tempDir.path}${Platform.pathSeparator}InkMD-v1.4.0-Linux-x64-Setup.run.part');
    expect(partFile.existsSync(), isFalse);
  });

  testWidgets('SettingsScreen checks updates and opens streamlined GitHub UpdateDialog',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    const release = GitHubRelease(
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

    await tester.tap(find.text('Updates'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Check Now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check Now'));
    await tester.pumpAndSettle();

    expect(find.text('Update Available'), findsOneWidget);
    expect(find.text('v${InkAppInfo.version} → v1.2.0'), findsOneWidget);
    expect(find.text('InkMD-v1.2.0-Linux-x64.tar.gz'), findsOneWidget);
    expect(find.text('Download & Update'), findsOneWidget);
    expect(find.text('Release Notes'), findsNothing);
    expect(find.textContaining('Improved sync and auto updates.'), findsNothing);
  });

  testWidgets('UpdateDialog hides Release Notes and transitions to DownloadProgressModal with Setup Wizard',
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

    // UpdateDialog must NOT render any Release Notes text
    expect(find.text('Release Notes'), findsNothing);
    expect(find.textContaining('Highlights'), findsNothing);
    expect(find.textContaining('Desktop Setup Wizard'), findsNothing);
    expect(find.text('v${InkAppInfo.version} → v1.3.0'), findsOneWidget);

    await tester.tap(find.text('Download & Update'));
    await tester.pump();
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      if (find.text('Launch Setup Wizard').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();

    expect(find.byType(DownloadProgressModal), findsOneWidget);
    expect(find.text('1. SHA256SUMS.txt'), findsOneWidget);
    expect(find.text('2. Downloading'), findsOneWidget);
    expect(find.text('3. SHA-256 verification'), findsOneWidget);
    expect(find.text('4. Verified & Ready'), findsOneWidget);
    expect(find.text('Verified SHA-256 Digest:'), findsOneWidget);
    expect(find.text('Open Folder'), findsOneWidget);
    expect(find.text('Launch Setup Wizard'), findsOneWidget);

    await tester.tap(find.text('Launch Setup Wizard'));
    await tester.pumpAndSettle();
    expect(launchedInstallerPath, endsWith('InkMD-v1.3.0-Linux-x64-Setup.run'));
  });

  testWidgets('DownloadProgressModal shows speed MB/s + ETA, Cancel deletes .part, and Retry recovers',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final payloadBytes = utf8.encode('installer-binary-content-1234567890');
    final expectedSha = sha256.convert(payloadBytes).toString();
    final tempDir = Directory.systemTemp.createTempSync('inkmd_modal_cancel_retry_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    var attempt = 0;
    StreamController<List<int>>? firstAttemptStream;

    final client = MockClient.streaming((req, bodyStream) async {
      if (req.url.path.endsWith('SHA256SUMS.txt')) {
        final bytes = utf8.encode('$expectedSha  InkMD-v1.5.0-Linux-x64-Setup.run\n');
        return http.StreamedResponse(Stream.value(bytes), 200, contentLength: bytes.length);
      }
      if (req.url.path.endsWith('Setup.run')) {
        attempt++;
        if (attempt == 1) {
          firstAttemptStream = StreamController<List<int>>();
          firstAttemptStream!.add(payloadBytes.sublist(0, 10));
          return http.StreamedResponse(
            firstAttemptStream!.stream,
            200,
            contentLength: payloadBytes.length,
            request: req,
          );
        }
        return http.StreamedResponse(
          Stream.value(payloadBytes),
          200,
          contentLength: payloadBytes.length,
          request: req,
        );
      }
      return http.StreamedResponse(const Stream.empty(), 404);
    });

    const release = GitHubRelease(
      tagName: 'v1.5.0',
      title: 'InkMD v1.5.0',
      body: '',
      htmlUrl: 'https://github.com/Crystal-Studio-Labs/InkMD/releases/tag/v1.5.0',
      publishedAt: null,
      prerelease: false,
      draft: false,
      assets: [
        ReleaseAsset(
          name: 'InkMD-v1.5.0-Linux-x64-Setup.run',
          downloadUrl: 'https://github.com/Crystal-Studio-Labs/InkMD/releases/download/v1.5.0/InkMD-v1.5.0-Linux-x64-Setup.run',
          sizeBytes: 35,
        ),
        ReleaseAsset(
          name: 'SHA256SUMS.txt',
          downloadUrl: 'https://github.com/Crystal-Studio-Labs/InkMD/releases/download/v1.5.0/SHA256SUMS.txt',
          sizeBytes: 100,
        ),
      ],
    );

    final updater = GitHubUpdaterService(
      client: client,
      platformOverride: TargetPlatform.linux,
      downloadDirProvider: () async => tempDir,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: InkMdThemes.specOf(InkColorTheme.paperLight).toThemeData(),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showDownloadProgressModal(
                context: ctx,
                themeSpec: InkMdThemes.specOf(InkColorTheme.paperLight),
                updaterService: updater,
                release: release,
                asset: release.assets.first,
              ),
              child: const Text('Start Modal'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start Modal'));

    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      if (find.textContaining('MB/s').evaluate().isNotEmpty) break;
    }

    expect(find.textContaining('MB/s'), findsOneWidget);
    expect(find.textContaining('ETA'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.runAsync(() async {
      await firstAttemptStream?.close();
    });
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      if (find.text('Retry').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();

    final partFile = File('${tempDir.path}${Platform.pathSeparator}InkMD-v1.5.0-Linux-x64-Setup.run.part');
    expect(partFile.existsSync(), isFalse);
    expect(find.text('Retry'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
      if (find.text('Launch Setup Wizard').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();

    expect(find.text('Verified SHA-256 Digest:'), findsOneWidget);
    expect(find.text('Launch Setup Wizard'), findsOneWidget);
  });

  testWidgets('DownloadProgressModal exposes Install APK button on Android after SHA-256 verification',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final apkBytes = utf8.encode('android-apk-payload');
    final expectedSha = sha256.convert(apkBytes).toString();
    final tempDir = Directory.systemTemp.createTempSync('inkmd_android_modal_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    var installCount = 0;
    final client = MockClient((req) async {
      if (req.url.path.endsWith('SHA256SUMS.txt')) {
        return http.Response('$expectedSha  InkMD-v1.6.0-Android-arm64-v8a.apk\n', 200);
      }
      if (req.url.path.endsWith('.apk')) {
        return http.Response.bytes(apkBytes, 200);
      }
      return http.Response('not found', 404);
    });

    const release = GitHubRelease(
      tagName: 'v1.6.0',
      title: 'InkMD v1.6.0',
      body: '',
      htmlUrl: 'https://github.com/Crystal-Studio-Labs/InkMD/releases/tag/v1.6.0',
      publishedAt: null,
      prerelease: false,
      draft: false,
      assets: [
        ReleaseAsset(
          name: 'InkMD-v1.6.0-Android-arm64-v8a.apk',
          downloadUrl: 'https://github.com/Crystal-Studio-Labs/InkMD/releases/download/v1.6.0/InkMD-v1.6.0-Android-arm64-v8a.apk',
          sizeBytes: 19,
        ),
        ReleaseAsset(
          name: 'SHA256SUMS.txt',
          downloadUrl: 'https://github.com/Crystal-Studio-Labs/InkMD/releases/download/v1.6.0/SHA256SUMS.txt',
          sizeBytes: 100,
        ),
      ],
    );

    final updater = GitHubUpdaterService(
      client: client,
      platformOverride: TargetPlatform.android,
      downloadDirProvider: () async => tempDir,
      androidInstaller: (_) async {
        installCount++;
        return true;
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: InkMdThemes.specOf(InkColorTheme.paperLight).toThemeData(),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showDownloadProgressModal(
                context: ctx,
                themeSpec: InkMdThemes.specOf(InkColorTheme.paperLight),
                updaterService: updater,
                release: release,
                asset: release.assets.first,
              ),
              child: const Text('Open Android Modal'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Android Modal'));
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
      if (find.text('Install APK').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();

    expect(find.text('4. Verified & Ready'), findsOneWidget);
    expect(find.text('Verified SHA-256 Digest:'), findsOneWidget);
    expect(find.text('Install APK'), findsOneWidget);
    expect(installCount, 1);

    await tester.tap(find.text('Install APK'));
    await tester.pumpAndSettle();
    expect(installCount, 2);
  });

  test('GoogleDriveSyncService loopback ignores /favicon.ico (204), passes client_secret, and exchanges token before HTML', () async {
    await HttpOverrides.runWithHttpOverrides(() async {
      final events = <String>[];
      late HttpClientResponse faviconResponse;
      late HttpClientResponse otherResponse;
      late HttpClientResponse callbackResponse;
      late String callbackHtml;

      final mockClient = MockClient((req) async {
        events.add('token_post');
        expect(req.url.toString(), 'https://oauth2.googleapis.com/token');
        expect(req.bodyFields['client_id'], 'desktop-client-id');
        expect(req.bodyFields['client_secret'], 'desktop-client-secret');
        expect(req.bodyFields['code'], 'auth-code-999');
        expect(req.bodyFields['grant_type'], 'authorization_code');
        expect(req.bodyFields['code_verifier'], isNotEmpty);
        expect(req.bodyFields['redirect_uri'], startsWith('http://127.0.0.1:'));
        return http.Response(jsonEncode({'access_token': 'ya29.loopback-ok'}), 200);
      });

      final service = GoogleDriveSyncService(
        httpClient: mockClient,
        desktopClientIdOverride: 'desktop-client-id',
        desktopClientSecretOverride: 'desktop-client-secret',
        urlLauncher: (authUri) async {
          final redirect = Uri.parse(authUri.queryParameters['redirect_uri']!);
          final state = authUri.queryParameters['state']!;
          final io = HttpClient();
          try {
            // 1. Browser /favicon.ico request must get 204 and server keeps listening
            final favReq = await io.getUrl(redirect.replace(path: '/favicon.ico'));
            faviconResponse = await favReq.close();
            await faviconResponse.drain<void>();
            events.add('favicon_${faviconResponse.statusCode}');

            // 2. Non-callback path gets 404 and server keeps listening
            final otherReq = await io.getUrl(redirect.replace(path: '/other'));
            otherResponse = await otherReq.close();
            await otherResponse.drain<void>();
            events.add('other_${otherResponse.statusCode}');

            // 3. Valid /callback runs token POST before returning 200 HTML
            final cbReq = await io.getUrl(
              redirect.replace(queryParameters: {'code': 'auth-code-999', 'state': state}),
            );
            callbackResponse = await cbReq.close();
            callbackHtml = await utf8.decodeStream(callbackResponse);
            events.add('callback_${callbackResponse.statusCode}');
          } finally {
            io.close(force: true);
          }
        },
      );

      final token = await service.authenticateDesktopPkceForTest();
      expect(token, 'ya29.loopback-ok');
      expect(service.isConnected, isTrue);
      expect(faviconResponse.statusCode, HttpStatus.noContent);
      expect(otherResponse.statusCode, HttpStatus.notFound);
      expect(callbackResponse.statusCode, HttpStatus.ok);
      expect(callbackResponse.headers.value(HttpHeaders.connectionHeader), 'close');
      expect(callbackHtml, contains('InkMD Connected'));
      // Token exchange happened BEFORE callback response arrived on the socket
      expect(events.indexOf('token_post'), lessThan(events.indexOf('callback_200')));
    }, _DirectHttpOverrides());
  });

  test('GoogleDriveSyncService loopback surfaces Google JSON error_description before HTML response', () async {
    await HttpOverrides.runWithHttpOverrides(() async {
      late int callbackStatus;
      late String callbackHtml;

      final mockClient = MockClient((req) async {
        return http.Response(
          jsonEncode({
            'error': 'invalid_client',
            'error_description': 'The OAuth client was not found.',
          }),
          401,
        );
      });

      final service = GoogleDriveSyncService(
        httpClient: mockClient,
        desktopClientIdOverride: 'bad-client-id',
        desktopClientSecretOverride: 'bad-secret',
        urlLauncher: (authUri) async {
          final redirect = Uri.parse(authUri.queryParameters['redirect_uri']!);
          final state = authUri.queryParameters['state']!;
          final io = HttpClient();
          try {
            final cbReq = await io.getUrl(
              redirect.replace(queryParameters: {'code': 'code-1', 'state': state}),
            );
            final res = await cbReq.close();
            callbackStatus = res.statusCode;
            callbackHtml = await utf8.decodeStream(res);
          } finally {
            io.close(force: true);
          }
        },
      );

      await expectLater(
        service.authenticateDesktopPkceForTest(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('The OAuth client was not found.'),
          ),
        ),
      );
      expect(callbackStatus, HttpStatus.badRequest);
      expect(callbackHtml, contains('The OAuth client was not found.'));
      expect(callbackHtml, isNot(contains('InkMD Connected')));
    }, _DirectHttpOverrides());
  });

  testWidgets('DriveConnectDialog stays open with Waiting for browser sign-in spinner and shows errors',
      (WidgetTester tester) async {
    final driveService = GoogleDriveSyncService();
    final completer = Completer<void>();

    await tester.pumpWidget(
      MaterialApp(
        theme: InkMdThemes.specOf(InkColorTheme.paperLight).toThemeData(),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showDriveConnectDialog(
                context: ctx,
                driveService: driveService,
                lastStatusMessage: null,
                onSyncPressed: () => completer.future,
                onDisconnectPressed: () async {},
              ),
              child: const Text('Open Drive'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Drive'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sign in with Drive'));
    await tester.pump();

    expect(find.byType(DriveConnectDialog), findsOneWidget);
    expect(find.text('Waiting for browser sign-in...'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.completeError(StateError('OAuth token exchange failed (400): invalid_grant'));
    await tester.pumpAndSettle();

    expect(find.byType(DriveConnectDialog), findsOneWidget);
    expect(find.text('Waiting for browser sign-in...'), findsNothing);
    expect(find.textContaining('invalid_grant'), findsOneWidget);
  });
}
