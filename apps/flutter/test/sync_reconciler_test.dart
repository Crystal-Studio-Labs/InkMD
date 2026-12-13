import 'package:flutter_test/flutter_test.dart';
import 'package:inkmd_flutter/features/vault/ink_document.dart';
import 'package:inkmd_flutter/features/sync/sync_reconciler.dart';

void main() {
  InkDocument makeDoc({
    String content = '# Hello',
    String? driveFileId,
    DateTime? lastSyncedAt,
    String? syncedHash,
    DateTime? updatedAt,
  }) {
    return InkDocument(
      id: 'doc-1',
      title: 'notes',
      content: content,
      createdAt: DateTime.utc(2026, 12, 1),
      updatedAt: updatedAt ?? DateTime.utc(2026, 12, 1, 10),
      driveFileId: driveFileId,
      lastSyncedAt: lastSyncedAt,
      syncedHash: syncedHash,
    );
  }

  group('reconcileDocuments', () {
    test('uploads local-only doc', () {
      final ops = reconcileDocuments([makeDoc()], []);
      expect(ops.single.type, SyncOperationType.uploadNew);
    });

    test('downloads remote-only markdown doc', () {
      final remote = DriveFileMeta(
        id: 'drive-1',
        name: 'remote.md',
        modifiedTime: DateTime.utc(2026, 12, 2),
      );
      final ops = reconcileDocuments([], [remote]);
      expect(ops.single.type, SyncOperationType.downloadNew);
    });

    test('pushes when only local edited', () {
      final doc = makeDoc(
        driveFileId: 'drive-1',
        lastSyncedAt: DateTime.utc(2026, 12, 1, 10),
        syncedHash: InkDocument.computeContentHash('# Old'),
        content: '# Local update',
        updatedAt: DateTime.utc(2026, 12, 1, 12),
      );
      final remote = DriveFileMeta(
        id: 'drive-1',
        name: 'notes.md',
        modifiedTime: DateTime.utc(2026, 12, 1, 10),
      );
      final ops = reconcileDocuments([doc], [remote]);
      expect(ops.single.type, SyncOperationType.uploadUpdate);
    });

    test('pulls when only remote edited', () {
      const content = '# Base';
      final doc = makeDoc(
        driveFileId: 'drive-1',
        lastSyncedAt: DateTime.utc(2026, 12, 1, 10),
        syncedHash: InkDocument.computeContentHash(content),
        content: content,
        updatedAt: DateTime.utc(2026, 12, 1, 10),
      );
      final remote = DriveFileMeta(
        id: 'drive-1',
        name: 'notes.md',
        modifiedTime: DateTime.utc(2026, 12, 1, 15),
      );
      final ops = reconcileDocuments([doc], [remote]);
      expect(ops.single.type, SyncOperationType.downloadUpdate);
    });

    test('creates conflict copy when both edited', () {
      final doc = makeDoc(
        driveFileId: 'drive-1',
        lastSyncedAt: DateTime.utc(2026, 12, 1, 10),
        syncedHash: InkDocument.computeContentHash('# Base'),
        content: '# Local edit',
        updatedAt: DateTime.utc(2026, 12, 1, 12),
      );
      final remote = DriveFileMeta(
        id: 'drive-1',
        name: 'notes.md',
        modifiedTime: DateTime.utc(2026, 12, 1, 13),
      );
      final ops = reconcileDocuments([doc], [remote]);
      expect(ops.single.type, SyncOperationType.conflictKeepBoth);
    });
  });
}
