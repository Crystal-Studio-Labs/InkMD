import '../../core/filename_utils.dart';
import '../vault/ink_document.dart';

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

List<SyncOperation> reconcileDocuments(
  List<InkDocument> localDocs,
  List<DriveFileMeta> remoteFiles,
) {
  final ops = <SyncOperation>[];
  final matchedRemoteIds = <String>{};
  final deletedRemoteIds = <String>{};

  final activeRemoteFiles = remoteFiles.where((r) => !r.trashed).toList();

  String normalizeBase(String name) => sanitizeFilename(
        name,
        fallback: 'untitled',
        stripAnyMarkdownExtension: true,
      ).toLowerCase();

  for (final local in localDocs) {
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

    final targetBase = normalizeBase(local.title);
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
            normalizeBase(r.name) == targetBase) {
          remote = r;
          break;
        }
      }
    }

    if (remote == null) {
      ops.add(
          SyncOperation(type: SyncOperationType.uploadNew, localDoc: local));
      continue;
    }

    matchedRemoteIds.add(remote.id);

    final lastSynced = local.lastSyncedAt;
    final currentHash = InkDocument.computeContentHash(local.content);

    final bool localChanged;
    if (local.syncedHash != null &&
        !InkDocument.isLegacyContentHash(local.syncedHash)) {
      localChanged = local.syncedHash != currentHash;
    } else if (lastSynced != null) {
      localChanged =
          local.updatedAt.isAfter(lastSynced.add(const Duration(seconds: 1)));
    } else {
      localChanged = true;
    }

    final remoteChanged = lastSynced == null ||
        remote.modifiedTime.isAfter(lastSynced.add(const Duration(seconds: 1)));

    // Unlinked same-name first sync: never silently overwrite remote without conflict copy
    if (lastSynced == null) {
      final diffMs =
          (local.updatedAt.difference(remote.modifiedTime).inMilliseconds)
              .abs();
      if (diffMs <= 2000) {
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

  return ops;
}
