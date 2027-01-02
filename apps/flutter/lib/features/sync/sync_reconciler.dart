import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../../core/filename_utils.dart';
import '../vault/ink_document.dart';

/// Controls whether reconciliation performs a targeted push-only pass
/// or a full two-way vault sync.
enum SyncMode {
  pushOnly,
  twoWay,
}

class DriveFileMeta {
  final String id;
  final String name;
  final DateTime modifiedTime;
  final String? md5Checksum;
  final bool trashed;

  const DriveFileMeta({
    required this.id,
    required this.name,
    required this.modifiedTime,
    this.md5Checksum,
    this.trashed = false,
  });
}

enum SyncOperationType {
  uploadNew,
  uploadUpdate,
  downloadNew,
  downloadUpdate,
  conflictKeepBoth,
  deleteRemote,
  purgeTombstone,
  noop,
}

class SyncOperation {
  final SyncOperationType type;
  final InkDocument? localDoc;
  final DriveFileMeta? remoteFile;

  const SyncOperation({
    required this.type,
    this.localDoc,
    this.remoteFile,
  });
}

/// Output of [mergeSyncResults], separating safe merged vault state from
/// document IDs that may be applied to an active editor buffer.
class SyncMergeResult {
  final List<InkDocument> mergedDocs;
  final Set<String> safeToApplyActiveIds;

  const SyncMergeResult({
    required this.mergedDocs,
    required this.safeToApplyActiveIds,
  });
}

/// Computes lowercase UTF-8 MD5 hex matching Google Drive's `md5Checksum`.
String computeMd5Checksum(String content) {
  return md5.convert(utf8.encode(content)).toString().toLowerCase();
}

/// Normalizes a note title or filename into a lowercase basename key for
/// collision/matching checks across local vault and Google Drive.
String normalizeSyncBaseName(String name) {
  return sanitizeFilename(
    name,
    fallback: 'untitled',
    stripAnyMarkdownExtension: true,
  ).toLowerCase();
}

bool _remoteMd5Matches(String localContent, DriveFileMeta remote) {
  final remoteMd5 = remote.md5Checksum;
  if (remoteMd5 == null || remoteMd5.isEmpty) return false;
  return remoteMd5.toLowerCase() == computeMd5Checksum(localContent);
}

bool _isLocalDocDirty(InkDocument local) {
  final currentHash = InkDocument.computeContentHash(local.content);
  if (local.syncedHash != null &&
      !InkDocument.isLegacyContentHash(local.syncedHash)) {
    return local.syncedHash != currentHash;
  }
  if (local.lastSyncedAt != null) {
    return local.updatedAt
        .isAfter(local.lastSyncedAt!.add(const Duration(seconds: 1)));
  }
  return true;
}

bool isDocumentLocallyDirty(InkDocument local) {
  if (local.isDeleted) {
    return local.driveFileId != null && local.driveFileId!.isNotEmpty;
  }
  return local.pendingDriveSync || _isLocalDocDirty(local);
}

List<SyncOperation> reconcileDocuments(
  List<InkDocument> localDocs,
  List<DriveFileMeta> remoteFiles, {
  SyncMode mode = SyncMode.twoWay,
  Set<String>? targetDocIds,
}) {
  final ops = <SyncOperation>[];
  final matchedRemoteIds = <String>{};
  final deletedRemoteIds = <String>{};

  final activeRemoteFiles = remoteFiles.where((r) => !r.trashed).toList();

  for (final local in localDocs) {
    if (mode == SyncMode.pushOnly) {
      if (targetDocIds != null && !targetDocIds.contains(local.id)) {
        continue;
      }
      if (!isDocumentLocallyDirty(local)) {
        continue;
      }
    }

    if (local.isDeleted) {
      final driveId = local.driveFileId;
      if (driveId != null && driveId.isNotEmpty) {
        deletedRemoteIds.add(driveId);
        DriveFileMeta? remote;
        for (final r in remoteFiles) {
          if (r.id == driveId) {
            remote = r;
            break;
          }
        }
        if (remote != null && !remote.trashed) {
          matchedRemoteIds.add(remote.id);
          ops.add(SyncOperation(
            type: SyncOperationType.deleteRemote,
            localDoc: local,
            remoteFile: remote,
          ));
          continue;
        }
      }
      ops.add(SyncOperation(
        type: SyncOperationType.purgeTombstone,
        localDoc: local,
      ));
      continue;
    }

    final targetBase = normalizeSyncBaseName(local.title);
    DriveFileMeta? remote;

    // 1. Match by persistent Drive file ID first
    if (local.driveFileId != null && local.driveFileId!.isNotEmpty) {
      for (final r in activeRemoteFiles) {
        if (r.id == local.driveFileId) {
          remote = r;
          break;
        }
      }
    }

    // 2. Fallback to case-insensitive basename match for unlinked files
    if (remote == null) {
      for (final r in activeRemoteFiles) {
        if (matchedRemoteIds.contains(r.id)) continue;
        if (hasSupportedMarkdownExtension(r.name) &&
            normalizeSyncBaseName(r.name) == targetBase) {
          remote = r;
          break;
        }
      }
    }

    if (remote == null) {
      ops.add(
        SyncOperation(type: SyncOperationType.uploadNew, localDoc: local),
      );
      continue;
    }

    matchedRemoteIds.add(remote.id);

    // Content-identical dedup (zero duplicate files & zero false conflicts)
    if (_remoteMd5Matches(local.content, remote)) {
      ops.add(SyncOperation(
        type: SyncOperationType.noop,
        localDoc: local.copyWith(driveFileId: remote.id),
        remoteFile: remote,
      ));
      continue;
    }

    final lastSynced = local.lastSyncedAt;
    final localChanged = _isLocalDocDirty(local);
    final remoteChanged = lastSynced == null ||
        remote.modifiedTime.isAfter(lastSynced.add(const Duration(seconds: 1)));

    // Unlinked same-name first sync: never silently overwrite either device
    if (lastSynced == null) {
      final hasRemoteMd5 =
          remote.md5Checksum != null && remote.md5Checksum!.isNotEmpty;
      final diffMs =
          (local.updatedAt.difference(remote.modifiedTime).inMilliseconds)
              .abs();
      if (!hasRemoteMd5 && diffMs <= 2000) {
        ops.add(SyncOperation(
          type: SyncOperationType.noop,
          localDoc: local.copyWith(driveFileId: remote.id),
          remoteFile: remote,
        ));
      } else {
        ops.add(SyncOperation(
          type: SyncOperationType.conflictKeepBoth,
          localDoc: local,
          remoteFile: remote,
        ));
      }
      continue;
    }

    if (mode == SyncMode.pushOnly) {
      if (localChanged && remoteChanged) {
        ops.add(SyncOperation(
          type: SyncOperationType.conflictKeepBoth,
          localDoc: local,
          remoteFile: remote,
        ));
      } else if (localChanged) {
        ops.add(SyncOperation(
          type: SyncOperationType.uploadUpdate,
          localDoc: local,
          remoteFile: remote,
        ));
      }
      // Never emit downloadUpdate in pushOnly mode (leave for next twoWay sync).
      continue;
    }

    if (localChanged && remoteChanged) {
      ops.add(SyncOperation(
        type: SyncOperationType.conflictKeepBoth,
        localDoc: local,
        remoteFile: remote,
      ));
    } else if (localChanged) {
      ops.add(SyncOperation(
        type: SyncOperationType.uploadUpdate,
        localDoc: local,
        remoteFile: remote,
      ));
    } else if (remoteChanged) {
      ops.add(SyncOperation(
        type: SyncOperationType.downloadUpdate,
        localDoc: local,
        remoteFile: remote,
      ));
    } else {
      ops.add(SyncOperation(
        type: SyncOperationType.noop,
        localDoc: local,
        remoteFile: remote,
      ));
    }
  }

  if (mode == SyncMode.twoWay) {
    for (final remote in activeRemoteFiles) {
      if (matchedRemoteIds.contains(remote.id)) continue;
      if (deletedRemoteIds.contains(remote.id)) continue;
      if (hasSupportedMarkdownExtension(remote.name)) {
        ops.add(SyncOperation(
          type: SyncOperationType.downloadNew,
          remoteFile: remote,
        ));
      }
    }
  }

  return ops;
}

/// Safely merges [syncedDocs] produced against [snapshotDocs] back into the
/// live [currentDocs] list without clobbering mid-sync edits or corrupting
/// sync baseline metadata (`syncedHash` / `lastSyncedAt`).
SyncMergeResult mergeSyncResults(
  List<InkDocument> currentDocs,
  List<InkDocument> snapshotDocs,
  List<InkDocument> syncedDocs, {
  Set<String> purgedTombstoneIds = const <String>{},
  Set<String> pulledDocIds = const <String>{},
}) {
  final snapshotById = <String, InkDocument>{
    for (final doc in snapshotDocs) doc.id: doc,
  };
  final syncedById = <String, InkDocument>{
    for (final doc in syncedDocs) doc.id: doc,
  };

  final mergedDocs = <InkDocument>[];
  final safeToApplyActiveIds = <String>{};
  final handledIds = <String>{};

  for (final current in currentDocs) {
    final id = current.id;
    final snap = snapshotById[id];

    if (purgedTombstoneIds.contains(id)) {
      final restoredOrEdited = snap == null ||
          !current.isDeleted ||
          current.content != snap.content ||
          current.title != snap.title;
      if (restoredOrEdited) {
        mergedDocs.add(current);
      }
      handledIds.add(id);
      continue;
    }

    final synced = syncedById[id];
    if (synced == null) {
      mergedDocs.add(current);
      handledIds.add(id);
      continue;
    }

    if (snap == null) {
      // Newly created local doc collided with a synced ID; never overwrite local.
      mergedDocs.add(current);
      handledIds.add(id);
      continue;
    }

    final editedMidSync = current.content != snap.content ||
        current.title != snap.title ||
        current.isDeleted != snap.isDeleted;

    if (editedMidSync) {
      // Preserve live edits and baseline metadata; only attach newly assigned Drive ID.
      mergedDocs.add(
        current.copyWith(
          driveFileId: current.driveFileId ?? synced.driveFileId,
          pendingDriveSync: true,
        ),
      );
    } else {
      mergedDocs.add(
        synced.copyWith(
          storageFilename: synced.storageFilename ?? current.storageFilename,
          externalPath: synced.externalPath ?? current.externalPath,
        ),
      );
      if (pulledDocIds.contains(id) && !current.pendingDriveSync) {
        safeToApplyActiveIds.add(id);
      }
    }

    handledIds.add(id);
  }

  for (final synced in syncedDocs) {
    if (handledIds.contains(synced.id)) continue;
    mergedDocs.add(synced);
    if (pulledDocIds.contains(synced.id) && !synced.pendingDriveSync) {
      safeToApplyActiveIds.add(synced.id);
    }
  }

  return SyncMergeResult(
    mergedDocs: mergedDocs,
    safeToApplyActiveIds: safeToApplyActiveIds,
  );
}
