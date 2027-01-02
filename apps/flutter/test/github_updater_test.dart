import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:inkmd_flutter/core/theme.dart';
import 'package:inkmd_flutter/features/sync/drive_connect_dialog.dart';
import 'package:inkmd_flutter/features/sync/google_drive_sync.dart';
import 'package:inkmd_flutter/features/updater/github_updater_service.dart';
import 'package:inkmd_flutter/features/updater/update_coordinator.dart';
import 'package:inkmd_flutter/features/updater/update_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _DirectHttpOverrides extends HttpOverrides {
  @override
  String findProxyFromEnvironment(Uri url, Map<String, String>? environment) =>
      'DIRECT';
}

void main() {
  test('compareSemver compares major, minor, patch, and numeric prereleases',
      () {
    expect(compareSemver('v1.0.1', '1.0.0'), greaterThan(0));
    expect(compareSemver('v1.10.0', 'v1.2.0'), greaterThan(0));
    expect(compareSemver('1.0.0', '1.0.0'), equals(0));
    expect(compareSemver('1.0.0-beta.1', '1.0.0'), lessThan(0));
    expect(compareSemver('1.0.0-beta.10', '1.0.0-beta.2'), greaterThan(0));
    expect(compareSemver('0.9.9', '1.0.0'), lessThan(0));
  });

  test('isTrustedUpdateUrl enforces strict HTTPS allowlist and port 443', () {
    expect(
      isTrustedUpdateUrl('https://ink-md.vercel.app/updates/latest.json'),
      isTrue,
    );
    expect(
      isTrustedUpdateUrl(
        'https://github.com/Crystal-Studio-Labs/InkMD/releases/download/v1.0.4/InkMD.apk',
      ),
      isTrue,
    );
    expect(
      isTrustedUpdateUrl('https://objects.githubusercontent.com/some/path'),
      isTrue,
    );
    expect(
      isTrustedUpdateUrl(
        'https://release-assets.githubusercontent.com/some/path',
      ),
      isTrue,
    );
    expect(isTrustedUpdateUrl('http://ink-md.vercel.app/latest.json'), isFalse);
    expect(isTrustedUpdateUrl('https://evil.example.com/InkMD.apk'), isFalse);
    expect(
      isTrustedUpdateUrl('https://user:pass@github.com/Crystal-Studio-Labs'),
      isFalse,
    );
    expect(isTrustedUpdateUrl('https://github.com:8443/foo'), isFalse);
    expect(isTrustedUpdateUrl('javascript:alert(1)'), isFalse);
  });

  test(
      'parseAndVerifyUpdateManifest verifies valid Ed25519 signature and rejects tampering',
      () async {
    final algorithm = Ed25519();
    final keyPair = await algorithm.newKeyPair();
    final publicKey = await keyPair.extractPublicKey();
    final pubKeyBase64 = base64Encode(publicKey.bytes);

    final unsigned = <String, dynamic>{
      'schemaVersion': 1,
      'version': '1.0.5',
      'channel': 'stable',
      'releaseDate': '2026-12-20T00:00:00Z',
      'notesUrl':
          'https://github.com/Crystal-Studio-Labs/InkMD/releases/tag/v1.0.5',
      'assets': <String, dynamic>{
        'InkMD-v1.0.5-Linux-x64.tar.gz': <String, dynamic>{
          'url':
              'https://github.com/Crystal-Studio-Labs/InkMD/releases/download/v1.0.5/InkMD-v1.0.5-Linux-x64.tar.gz',
          'sha256': 'a' * 64,
          'sizeBytes': 1234,
          'platform': 'linux',
          'arch': 'x64',
          'kind': 'tar.gz',
        },
      },
    };

    final canonical = canonicalJsonEncode(unsigned);
    final sig = await algorithm.sign(utf8.encode(canonical), keyPair: keyPair);
    final signed = <String, dynamic>{
      ...unsigned,
      'signature': base64Encode(sig.bytes),
    };

    final parsed = await parseAndVerifyUpdateManifest(
      jsonEncode(signed),
      publicKeyBase64: pubKeyBase64,
    );
    expect(parsed.normalizedVersion, '1.0.5');
    expect(parsed.signatureVerified, isTrue);
    expect(parsed.assets, hasLength(1));

    // Tampering with version must fail verification
    final tampered = <String, dynamic>{
      ...signed,
      'version': '9.9.9',
    };
    await expectLater(
      parseAndVerifyUpdateManifest(
        jsonEncode(tampered),
        publicKeyBase64: pubKeyBase64,
      ),
      throwsStateError,
    );

    // Missing signature must fail when public key is supplied
    await expectLater(
      parseAndVerifyUpdateManifest(
        jsonEncode(unsigned),
        publicKeyBase64: pubKeyBase64,
      ),
      throwsStateError,
    );
  });

  test(
      'UpdateCoordinator state machine stages verified update and emits notice',
      () async {
    SharedPreferences.setMockInitialValues({});
    final payloadBytes = utf8.encode('signed-release-tar-gz-payload');
    final validSha = sha256.convert(payloadBytes).toString();
    final tempDir = await Directory.systemTemp.createTemp('inkmd_coord_test_');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final algorithm = Ed25519();
    final keyPair = await algorithm.newKeyPair();
    final pubKey = await keyPair.extractPublicKey();
    final pubKeyBase64 = base64Encode(pubKey.bytes);

    final unsigned = <String, dynamic>{
      'schemaVersion': 1,
      'version': '1.0.5',
      'channel': 'stable',
      'assets': <String, dynamic>{
        'InkMD-v1.0.5-Android-arm64-v8a.apk': <String, dynamic>{
          'url':
              'https://github.com/Crystal-Studio-Labs/InkMD/releases/download/v1.0.5/InkMD-v1.0.5-Android-arm64-v8a.apk',
          'sha256': validSha,
          'sizeBytes': payloadBytes.length,
          'platform': 'android',
          'arch': 'arm64-v8a',
          'kind': 'apk-direct',
        },
      },
    };
    final sig = await algorithm.sign(
      utf8.encode(canonicalJsonEncode(unsigned)),
      keyPair: keyPair,
    );
    final manifestJson = jsonEncode({
      ...unsigned,
      'signature': base64Encode(sig.bytes),
    });

    final client = MockClient((req) async {
      if (req.url.toString() == kPrimaryUpdateManifestUrl) {
        return http.Response(manifestJson, 200, headers: {'etag': '"v105"'});
      }
      if (req.url.path.endsWith('.apk')) {
        return http.Response.bytes(payloadBytes, 200);
      }
      return http.Response('not found', 404);
    });

    final service = GitHubUpdaterService(
      client: client,
      platformOverride: TargetPlatform.android,
      abiProvider: () async => 'arm64-v8a',
      flavorProvider: () async => 'direct',
      versionProvider: () async => '1.0.4',
      downloadDirProvider: () async => tempDir,
      publicKeyBase64: pubKeyBase64,
    );

    final notices = <UpdateNoticeEvent>[];
    final coordinator = UpdateCoordinator(
      service: service,
      initialVersion: '1.0.4',
      initialDelay: const Duration(hours: 1),
      checkInterval: const Duration(hours: 24),
    );
    final sub = coordinator.notices.listen(notices.add);
    addTearDown(() async {
      await sub.cancel();
      coordinator.dispose();
    });

    await coordinator.runBackgroundCheck(force: true);
    await Future<void>.delayed(Duration.zero);
    expect(coordinator.state.stage, UpdateStage.restartReady);
    expect(coordinator.state.availableVersion, '1.0.5');
    expect(coordinator.state.isRestartReady, isTrue);
    expect(coordinator.state.signatureVerified, isTrue);
    expect(coordinator.state.stagedSha256, validSha);
    expect(
      notices.any((n) => n.kind == UpdateNoticeKind.restartReady),
      isTrue,
    );
  });

  testWidgets('UpdateReadyChip renders passively only when restartReady',
      (WidgetTester tester) async {
    var restarted = false;
    final spec = InkMdThemes.specOf(InkColorTheme.paperLight);
    final idle = const UpdateCoordinatorState(
      stage: UpdateStage.idle,
      currentVersion: '1.0.4',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: spec.toThemeData(),
        home: Scaffold(
          body: UpdateReadyChip(
            themeSpec: spec,
            state: idle,
            onRestart: () => restarted = true,
          ),
        ),
      ),
    );
    expect(find.textContaining('Restart'), findsNothing);

    final tempFile = File('${Directory.systemTemp.path}/inkmd_dummy_chip.bin');
    final ready = UpdateCoordinatorState(
      stage: UpdateStage.restartReady,
      currentVersion: '1.0.4',
      availableVersion: '1.0.5',
      stagedFile: tempFile,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: spec.toThemeData(),
        home: Scaffold(
          body: UpdateReadyChip(
            themeSpec: spec,
            state: ready,
            onRestart: () => restarted = true,
          ),
        ),
      ),
    );
    expect(find.textContaining('v1.0.5 ready'), findsOneWidget);
    await tester.tap(find.textContaining('v1.0.5 ready'));
    expect(restarted, isTrue);
  });

  test('createTunedHttpClient disables autoUncompress and sets 20s timeout',
      () {
    final client = GitHubUpdaterService.createTunedHttpClient();
    addTearDown(() => client.close(force: true));
    expect(client.autoUncompress, isFalse);
    expect(client.connectionTimeout, const Duration(seconds: 20));
  });

  test(
      'selectPlatformAsset prefers Setup installers on Windows/Linux and falls back cleanly',
      () {
    const installerAssets = [
      ReleaseAsset(
        name: 'InkMD-v1.1.0-Android-Universal.apk',
        downloadUrl: 'https://github.com/u.apk',
        sizeBytes: 60,
      ),
      ReleaseAsset(
        name: 'InkMD-v1.1.0-Android-arm64-v8a.apk',
        downloadUrl: 'https://github.com/arm64.apk',
        sizeBytes: 22,
      ),
      ReleaseAsset(
        name: 'InkMD-v1.1.0-Windows-x64.zip',
        downloadUrl: 'https://github.com/win.zip',
        sizeBytes: 14,
      ),
      ReleaseAsset(
        name: 'InkMD-v1.1.0-Windows-x64-Setup.exe',
        downloadUrl: 'https://github.com/win-setup.exe',
        sizeBytes: 16,
      ),
      ReleaseAsset(
        name: 'InkMD-v1.1.0-Linux-x64.tar.gz',
        downloadUrl: 'https://github.com/lin.tar.gz',
        sizeBytes: 12,
      ),
      ReleaseAsset(
        name: 'InkMD-v1.1.0-Linux-x64.AppImage',
        downloadUrl: 'https://github.com/lin.AppImage',
        sizeBytes: 18,
      ),
      ReleaseAsset(
        name: 'InkMD-v1.1.0-Linux-x64-Setup.run',
        downloadUrl: 'https://github.com/lin-setup.run',
        sizeBytes: 15,
      ),
    ];

    expect(
      selectPlatformAsset(
        installerAssets,
        TargetPlatform.android,
        androidAbi: 'arm64-v8a',
      )?.name,
      equals('InkMD-v1.1.0-Android-arm64-v8a.apk'),
    );
    expect(
      selectPlatformAsset(
        installerAssets,
        TargetPlatform.android,
        androidAbi: 'unknown-abi',
      )?.name,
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
  });

  test(
      'GoogleDriveSyncService loopback ignores /favicon.ico (204), passes client_secret, and exchanges token before HTML',
      () async {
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
        return http.Response(
          jsonEncode({'access_token': 'ya29.loopback-ok'}),
          200,
        );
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
            final favReq =
                await io.getUrl(redirect.replace(path: '/favicon.ico'));
            faviconResponse = await favReq.close();
            await faviconResponse.drain<void>();
            events.add('favicon_${faviconResponse.statusCode}');

            final otherReq = await io.getUrl(redirect.replace(path: '/other'));
            otherResponse = await otherReq.close();
            await otherResponse.drain<void>();
            events.add('other_${otherResponse.statusCode}');

            final cbReq = await io.getUrl(
              redirect.replace(
                queryParameters: {'code': 'auth-code-999', 'state': state},
              ),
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
      expect(callbackHtml, contains('InkMD Connected'));
      expect(
        events.indexOf('token_post'),
        lessThan(events.indexOf('callback_200')),
      );
    }, _DirectHttpOverrides());
  });

  testWidgets(
      'DriveConnectDialog stays open with Waiting for browser sign-in spinner and shows errors',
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

    completer.completeError(
      StateError('OAuth token exchange failed (400): invalid_grant'),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DriveConnectDialog), findsOneWidget);
    expect(find.text('Waiting for browser sign-in...'), findsNothing);
    expect(find.textContaining('invalid_grant'), findsOneWidget);
  });
}
