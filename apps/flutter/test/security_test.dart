import 'package:flutter_test/flutter_test.dart';
import 'package:inkmd_flutter/features/sync/google_drive_sync.dart';

void main() {
  group('Flutter Drive sync security guards', () {
    test('escapes Drive query single quotes and backslashes', () {
      expect(escapeDriveQueryValue("my'note\\test"), r"my\'note\\test");
    });

    test('sanitizes traversal paths and invalid filename chars', () {
      expect(sanitizeDriveFilename('../../secret/../../note.md'), '____secret_____note');
      expect(sanitizeDriveFilename(''), 'untitled');
    });
  });
}
