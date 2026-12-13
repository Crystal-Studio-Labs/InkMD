import '../models/ink_document.dart';

class DriveFileMeta {
  final String id;
  final String name;
  final DateTime modifiedTime;
  final String? md5Checksum;

  const DriveFileMeta({
    required this.id,
    required this.name,
    required this.modifiedTime,
    this.md5Checksum,
  });
}

enum SyncOperationType {
  uploadNew,
  uploadUpdate,
  downloadNew,
  downloadUpdate,
  conflictKeepBoth,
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

  String normalizeName(String title) =>
      (title.endsWith('.md') ? title : '$title.md').toLowerCase();

  for (final local in localDocs) {
    final targetName = normalizeName(local.title);
    DriveFileMeta? remote;

    for (final r in remoteFiles) {
      if (local.driveFileId != null && r.id == local.driveFileId) {
        remote = r;
        break;
      }
    }
    remote ??= remoteFiles.cast<DriveFileMeta?>().firstWhere(
          (r) => r!.name.toLowerCase() == targetName,
          orElse: () => null,
        );

    if (remote == null) {
      ops.add(SyncOperation(type: SyncOperationType.uploadNew, localDoc: local));
      continue;
    }

    matchedRemoteIds.add(remote.id);

    final lastSynced = local.lastSyncedAt;
    final currentHash = InkDocument.computeContentHash(local.content);
    final localChanged = local.syncedHash != null
        ? local.syncedHash != currentHash
        : (lastSynced == null || local.updatedAt.isAfter(lastSynced));
    final remoteChanged = lastSynced == null ||
        remote.modifiedTime.isAfter(lastSynced.add(const Duration(seconds: 1)));

    if (lastSynced == null) {
      final diffMs =
          (local.updatedAt.difference(remote.modifiedTime).inMilliseconds).abs();
      if (diffMs <= 2000) {
        ops.add(SyncOperation(
          type: SyncOperationType.noop,
          localDoc: local.copyWith(driveFileId: remote.id),
        ));
      } else if (local.updatedAt.isAfter(remote.modifiedTime)) {
        ops.add(SyncOperation(
          type: SyncOperationType.uploadUpdate,
          localDoc: local,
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
      ops.add(SyncOperation(type: SyncOperationType.noop, localDoc: local));
    }
  }

  for (final remote in remoteFiles) {
    if (!matchedRemoteIds.contains(remote.id) &&
        remote.name.toLowerCase().endsWith('.md')) {
      ops.add(SyncOperation(
        type: SyncOperationType.downloadNew,
        remoteFile: remote,
      ));
    }
  }

  return ops;
}
