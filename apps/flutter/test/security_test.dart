import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkmd_flutter/features/sync/google_drive_sync.dart';

class _DirectHttpOverrides extends HttpOverrides {
  @override
  String findProxyFromEnvironment(Uri url, Map<String, String>? environment) =>
      'DIRECT';
}

void main() {
  group('Flutter Drive sync security guards', () {
    test('escapes Drive query single quotes and backslashes', () {
      expect(escapeDriveQueryValue("my'note\\test"), r"my\'note\\test");
    });

    test('sanitizes traversal paths and invalid filename chars', () {
      expect(sanitizeDriveFilename('../../secret/../../note.md'),
          '____secret_____note');
      expect(sanitizeDriveFilename(''), 'untitled');
    });

    test('escapes HTML in loopback OAuth error responses and rejects ?error=',
        () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        late String html;
        late int status;
        final service = GoogleDriveSyncService(
          desktopClientIdOverride: 'test-id',
          urlLauncher: (authUri) async {
            final redirect =
                Uri.parse(authUri.queryParameters['redirect_uri']!);
            final io = HttpClient();
            try {
              final req = await io.getUrl(
                redirect.replace(
                  queryParameters: {
                    'error': 'access_denied',
                    'error_description': '<script>alert(1)</script>',
                  },
                ),
              );
              final res = await req.close();
              status = res.statusCode;
              html = await utf8.decodeStream(res);
            } finally {
              io.close(force: true);
            }
          },
        );

        await expectLater(
          service.authenticateDesktopPkceForTest(),
          throwsA(isA<StateError>()),
        );
        expect(status, HttpStatus.badRequest);
        expect(html, isNot(contains('<script>')));
        expect(html, contains('&lt;script&gt;alert(1)&lt;/script&gt;'));
      }, _DirectHttpOverrides());
    });
  });
}
