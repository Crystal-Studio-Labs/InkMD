import 'package:flutter_test/flutter_test.dart';
import 'package:inkmd_flutter/core/notification_service.dart';
import 'package:inkmd_flutter/features/sync/drive_sync_queue.dart';
import 'package:inkmd_flutter/features/sync/google_drive_sync.dart';
import 'package:inkmd_flutter/features/sync/secure_token_store.dart';
import 'package:inkmd_flutter/features/sync/sync_reconciler.dart';
import 'package:inkmd_flutter/features/vault/ink_document.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  InkDocument makeDoc({
    String id = 'doc-1',
    String title = 'notes',
    String content = '# Hello',
    String? driveFileId,
    DateTime? lastSyncedAt,
    String? syncedHash,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) {
    return InkDocument(
      id: id,
      title: title,
      content: content,
      createdAt: DateTime.utc(2026, 12, 1),
      updatedAt: updatedAt ?? DateTime.utc(2026, 12, 1, 10),
      driveFileId: driveFileId,
      lastSyncedAt: lastSyncedAt,
      syncedHash: syncedHash,
      deletedAt: deletedAt,
    );
  }

  group('Full reconcileDocuments matrix', () {
    test(
        'handles uploadNew, downloadNew, uploadUpdate, downloadUpdate, conflict',
        () {
      expect(
        reconcileDocuments([makeDoc()], const []).single.type,
        SyncOperationType.uploadNew,
      );

      final remoteOnly = DriveFileMeta(
        id: 'drive-1',
        name: 'remote.markdown',
        modifiedTime: DateTime.utc(2026, 12, 2),
      );
      expect(
        reconcileDocuments(const [], [remoteOnly]).single.type,
        SyncOperationType.downloadNew,
      );

      final localEdited = makeDoc(
        driveFileId: 'drive-1',
        lastSyncedAt: DateTime.utc(2026, 12, 1, 10),
        syncedHash: InkDocument.computeContentHash('# Base'),
        content: '# Local edit',
        updatedAt: DateTime.utc(2026, 12, 1, 12),
      );
      final remoteUnchanged = DriveFileMeta(
        id: 'drive-1',
        name: 'notes.md',
        modifiedTime: DateTime.utc(2026, 12, 1, 10),
      );
      expect(
        reconcileDocuments([localEdited], [remoteUnchanged]).single.type,
        SyncOperationType.uploadUpdate,
      );

      final localUnchanged = makeDoc(
        driveFileId: 'drive-1',
        lastSyncedAt: DateTime.utc(2026, 12, 1, 10),
        syncedHash: InkDocument.computeContentHash('# Base'),
        content: '# Base',
      );
      final remoteNewer = DriveFileMeta(
        id: 'drive-1',
        name: 'notes.md',
        modifiedTime: DateTime.utc(2026, 12, 1, 14),
      );
      expect(
        reconcileDocuments([localUnchanged], [remoteNewer]).single.type,
        SyncOperationType.downloadUpdate,
      );

      expect(
        reconcileDocuments([localEdited], [remoteNewer]).single.type,
        SyncOperationType.conflictKeepBoth,
      );
    });

    test(
        'deletes remote on local tombstone and purges when remote already gone',
        () {
      final tombstonePresent = makeDoc(
        driveFileId: 'drive-1',
        deletedAt: DateTime.utc(2026, 12, 2),
      );
      final remote = DriveFileMeta(
        id: 'drive-1',
        name: 'notes.md',
        modifiedTime: DateTime.utc(2026, 12, 1),
      );
      expect(
        reconcileDocuments([tombstonePresent], [remote]).single.type,
        SyncOperationType.deleteRemote,
      );
      expect(
        reconcileDocuments([tombstonePresent], const []).single.type,
        SyncOperationType.purgeTombstone,
      );
    });

    test(
        'ignores trashed remote files and recognizes all 5 markdown extensions',
        () {
      final remotes = [
        DriveFileMeta(
          id: 'trashed',
          name: 'old.md',
          modifiedTime: DateTime.utc(2026, 12, 2),
          trashed: true,
        ),
        DriveFileMeta(
          id: 'r1',
          name: 'a.md',
          modifiedTime: DateTime.utc(2026, 12, 2),
        ),
        DriveFileMeta(
          id: 'r2',
          name: 'b.markdown',
          modifiedTime: DateTime.utc(2026, 12, 2),
        ),
        DriveFileMeta(
          id: 'r3',
          name: 'c.mkd',
          modifiedTime: DateTime.utc(2026, 12, 2),
        ),
        DriveFileMeta(
          id: 'r4',
          name: 'd.mdx',
          modifiedTime: DateTime.utc(2026, 12, 2),
        ),
        DriveFileMeta(
          id: 'r5',
          name: 'e.txt',
          modifiedTime: DateTime.utc(2026, 12, 2),
        ),
      ];
      final ops = reconcileDocuments(const [], remotes);
      expect(ops, hasLength(5));
      expect(
        ops.every((o) => o.type == SyncOperationType.downloadNew),
        isTrue,
      );
    });

    test('detects UTF-8 SHA-256 hashes vs legacy 8-char FNV-1a hashes', () {
      final sha = InkDocument.computeContentHash('hello world');
      expect(sha.length, 64);
      expect(InkDocument.isLegacyContentHash(sha), isFalse);
      expect(InkDocument.isLegacyContentHash('a1b2c3d4'), isTrue);
    });
  });

  group('DriveSyncQueue & NotificationService', () {
    test('NotificationService coalesces by category and honors toggles',
        () async {
      SharedPreferences.setMockInitialValues({});
      final notifications = NotificationService();
      addTearDown(notifications.dispose);

      notifications.notifyDrive(
        title: 'Sync 1',
        message: 'Uploading...',
        duration: Duration.zero,
      );
      notifications.notifyDrive(
        title: 'Sync 2',
        message: 'Synced 3 files',
        duration: Duration.zero,
      );
      expect(notifications.activeNotifications, hasLength(1));
      expect(notifications.activeNotifications.single.title, 'Sync 2');

      await notifications.setNotifyDriveSync(false);
      expect(notifications.activeNotifications, isEmpty);
      final ignored = notifications.notifyDrive(
        title: 'Sync 3',
        message: 'Should be suppressed',
      );
      expect(ignored, isNull);
    });

    test('DriveSyncQueue initializes cleanly with InMemoryTokenStore',
        () async {
      SharedPreferences.setMockInitialValues({});
      final service = GoogleDriveSyncService(
        tokenStore: InMemoryTokenStore(),
      );
      final queue = DriveSyncQueue(
        driveService: service,
        getDocuments: () async => const <InkDocument>[],
        onSyncApplied: (_) async {},
        debounceDuration: const Duration(milliseconds: 50),
      );
      addTearDown(queue.dispose);

      await queue.loadPreferences();
      expect(queue.badgeState, SyncBadgeState.disconnected);
      expect(queue.autoSyncEnabled, isTrue);

      await queue.setAutoSyncEnabled(false);
      expect(queue.autoSyncEnabled, isFalse);
    });
  });
}
