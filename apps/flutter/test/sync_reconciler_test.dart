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

    test('pushOnly isolates dirty docs and never pulls remote updates', () {
      const base = '# Base';
      final cleanDoc = InkDocument(
        id: 'clean-1',
        title: 'clean',
        content: base,
        createdAt: DateTime.utc(2026, 12, 1),
        updatedAt: DateTime.utc(2026, 12, 1, 10),
        driveFileId: 'drive-clean',
        lastSyncedAt: DateTime.utc(2026, 12, 1, 10),
        syncedHash: InkDocument.computeContentHash(base),
      );
      final dirtyDoc = InkDocument(
        id: 'dirty-1',
        title: 'dirty',
        content: '# Local draft',
        createdAt: DateTime.utc(2026, 12, 1),
        updatedAt: DateTime.utc(2026, 12, 1, 12),
        driveFileId: 'drive-dirty',
        lastSyncedAt: DateTime.utc(2026, 12, 1, 10),
        syncedHash: InkDocument.computeContentHash(base),
        pendingDriveSync: true,
      );
      final remoteCleanNewer = DriveFileMeta(
        id: 'drive-clean',
        name: 'clean.md',
        modifiedTime: DateTime.utc(2026, 12, 1, 15),
      );
      final remoteDirtySame = DriveFileMeta(
        id: 'drive-dirty',
        name: 'dirty.md',
        modifiedTime: DateTime.utc(2026, 12, 1, 10),
      );
      final remoteOtherNew = DriveFileMeta(
        id: 'drive-other',
        name: 'other.md',
        modifiedTime: DateTime.utc(2026, 12, 1, 16),
      );

      final ops = reconcileDocuments(
        [cleanDoc, dirtyDoc],
        [remoteCleanNewer, remoteDirtySame, remoteOtherNew],
        mode: SyncMode.pushOnly,
      );
      expect(ops, hasLength(1));
      expect(ops.single.type, SyncOperationType.uploadUpdate);
      expect(ops.single.localDoc?.id, 'dirty-1');
    });

    test('pushOnly respects targetDocIds filter and conflict check', () {
      const base = '# Base';
      final a = InkDocument(
        id: 'a',
        title: 'a',
        content: '# A edited',
        createdAt: DateTime.utc(2026, 12, 1),
        updatedAt: DateTime.utc(2026, 12, 1, 12),
        driveFileId: 'drive-a',
        lastSyncedAt: DateTime.utc(2026, 12, 1, 10),
        syncedHash: InkDocument.computeContentHash(base),
        pendingDriveSync: true,
      );
      final b = InkDocument(
        id: 'b',
        title: 'b',
        content: '# B edited',
        createdAt: DateTime.utc(2026, 12, 1),
        updatedAt: DateTime.utc(2026, 12, 1, 12),
        driveFileId: 'drive-b',
        lastSyncedAt: DateTime.utc(2026, 12, 1, 10),
        syncedHash: InkDocument.computeContentHash(base),
        pendingDriveSync: true,
      );
      final remotes = [
        DriveFileMeta(
          id: 'drive-a',
          name: 'a.md',
          modifiedTime: DateTime.utc(2026, 12, 1, 14),
        ),
        DriveFileMeta(
          id: 'drive-b',
          name: 'b.md',
          modifiedTime: DateTime.utc(2026, 12, 1, 10),
        ),
      ];

      final ops = reconcileDocuments(
        [a, b],
        remotes,
        mode: SyncMode.pushOnly,
        targetDocIds: {'a'},
      );
      expect(ops, hasLength(1));
      expect(ops.single.type, SyncOperationType.conflictKeepBoth);
      expect(ops.single.localDoc?.id, 'a');
    });

    test('md5Checksum dedups same-name notes with identical content', () {
      const sameContent = '# Shared note from Phone and Desktop';
      final local = makeDoc(
        content: sameContent,
        updatedAt: DateTime.utc(2026, 12, 1, 10, 0),
      );
      final remote = DriveFileMeta(
        id: 'drive-shared',
        name: 'notes.md',
        modifiedTime: DateTime.utc(2026, 12, 1, 10, 5),
        md5Checksum: computeMd5Checksum(sameContent),
      );

      final twoWayOps = reconcileDocuments([local], [remote]);
      expect(twoWayOps.single.type, SyncOperationType.noop);
      expect(twoWayOps.single.localDoc?.driveFileId, 'drive-shared');

      final pushOps = reconcileDocuments(
        [local],
        [remote],
        mode: SyncMode.pushOnly,
      );
      expect(pushOps.single.type, SyncOperationType.noop);
      expect(pushOps.single.localDoc?.driveFileId, 'drive-shared');
    });

    test('first-sync same-name with divergent md5 conflicts even within 2s',
        () {
      final local = makeDoc(
        content: '# Desktop version',
        updatedAt: DateTime.utc(2026, 12, 1, 10, 0, 0),
      );
      final remote = DriveFileMeta(
        id: 'drive-race',
        name: 'notes.md',
        modifiedTime: DateTime.utc(2026, 12, 1, 10, 0, 1),
        md5Checksum: computeMd5Checksum('# Phone version'),
      );

      final ops = reconcileDocuments([local], [remote]);
      expect(ops.single.type, SyncOperationType.conflictKeepBoth);
    });
  });

  group('mergeSyncResults', () {
    test(
        'preserves mid-sync edits and does NOT overwrite syncedHash/lastSyncedAt',
        () {
      final baselineTime = DateTime.utc(2026, 12, 1, 9);
      final baselineHash = InkDocument.computeContentHash('# Baseline');
      final snapshotTime = DateTime.utc(2026, 12, 1, 10);
      final snapshotHash = InkDocument.computeContentHash('# A');

      final snap = InkDocument(
        id: 'doc-1',
        title: 'notes',
        content: '# A',
        createdAt: DateTime.utc(2026, 12, 1),
        updatedAt: snapshotTime,
        lastSyncedAt: baselineTime,
        syncedHash: baselineHash,
        pendingDriveSync: true,
      );
      final live = snap.copyWith(
        content: '# A + B',
        updatedAt: DateTime.utc(2026, 12, 1, 10, 0, 2),
        pendingDriveSync: true,
      );
      final synced = snap.copyWith(
        driveFileId: 'drive-new-1',
        lastSyncedAt: snapshotTime,
        syncedHash: snapshotHash,
        pendingDriveSync: false,
      );

      final merged = mergeSyncResults(
        [live],
        [snap],
        [synced],
        pulledDocIds: {'doc-1'},
      );
      expect(merged.mergedDocs, hasLength(1));
      final resultDoc = merged.mergedDocs.single;
      expect(resultDoc.content, '# A + B');
      expect(resultDoc.driveFileId, 'drive-new-1');
      expect(resultDoc.pendingDriveSync, isTrue);
      // Critical: baseline metadata MUST remain unchanged until A + B is uploaded.
      expect(resultDoc.syncedHash, baselineHash);
      expect(resultDoc.lastSyncedAt, baselineTime);
      expect(merged.safeToApplyActiveIds, isEmpty);
    });

    test(
        'safeToApplyActiveIds only allows clean pulled docs not edited mid-sync',
        () {
      final t1 = DateTime.utc(2026, 12, 1, 10);
      final h1 = InkDocument.computeContentHash('# Old');
      final h2 = InkDocument.computeContentHash('# Remote new');

      final cleanLocal = InkDocument(
        id: 'clean',
        title: 'clean',
        content: '# Old',
        createdAt: DateTime.utc(2026, 12, 1),
        updatedAt: t1,
        driveFileId: 'd-clean',
        lastSyncedAt: t1,
        syncedHash: h1,
        pendingDriveSync: false,
      );
      final dirtyLocal = InkDocument(
        id: 'dirty',
        title: 'dirty',
        content: '# Old',
        createdAt: DateTime.utc(2026, 12, 1),
        updatedAt: t1,
        driveFileId: 'd-dirty',
        lastSyncedAt: t1,
        syncedHash: h1,
        pendingDriveSync: true,
      );
      final syncedClean = cleanLocal.copyWith(
        content: '# Remote new',
        syncedHash: h2,
        lastSyncedAt: DateTime.utc(2026, 12, 1, 12),
        pendingDriveSync: false,
      );
      final syncedDirty = dirtyLocal.copyWith(
        content: '# Remote other',
        syncedHash: h2,
        lastSyncedAt: DateTime.utc(2026, 12, 1, 12),
        pendingDriveSync: false,
      );
      final remoteBrandNew = InkDocument(
        id: 'drive-new',
        title: 'remote',
        content: '# Hello',
        createdAt: t1,
        updatedAt: t1,
        driveFileId: 'new',
        lastSyncedAt: t1,
        syncedHash: InkDocument.computeContentHash('# Hello'),
      );

      final merged = mergeSyncResults(
        [cleanLocal, dirtyLocal],
        [cleanLocal, dirtyLocal],
        [syncedClean, syncedDirty, remoteBrandNew],
        pulledDocIds: {'clean', 'dirty', 'drive-new'},
      );
      expect(merged.safeToApplyActiveIds, containsAll(['clean', 'drive-new']));
      expect(merged.safeToApplyActiveIds, isNot(contains('dirty')));
    });

    test('purges tombstones unless restored mid-sync', () {
      final tomb = InkDocument(
        id: 't1',
        title: 'gone',
        content: 'bye',
        createdAt: DateTime.utc(2026, 12, 1),
        updatedAt: DateTime.utc(2026, 12, 1),
        deletedAt: DateTime.utc(2026, 12, 2),
      );
      final restored = tomb.copyWith(clearDeletedAt: true);

      final purged = mergeSyncResults(
        [tomb],
        [tomb],
        const [],
        purgedTombstoneIds: {'t1'},
      );
      expect(purged.mergedDocs, isEmpty);

      final kept = mergeSyncResults(
        [restored],
        [tomb],
        const [],
        purgedTombstoneIds: {'t1'},
      );
      expect(kept.mergedDocs.single.id, 't1');
    });
  });
}
