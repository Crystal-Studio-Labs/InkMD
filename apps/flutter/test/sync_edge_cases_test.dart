import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:inkmd_flutter/core/notification_service.dart';
import 'package:inkmd_flutter/core/permission_service.dart';
import 'package:inkmd_flutter/features/sync/background_sync_worker.dart';
import 'package:inkmd_flutter/features/sync/drive_sync_queue.dart';
import 'package:inkmd_flutter/features/sync/google_drive_sync.dart';
import 'package:inkmd_flutter/features/sync/secure_token_store.dart';
import 'package:inkmd_flutter/features/sync/sync_reconciler.dart';
import 'package:inkmd_flutter/features/vault/ink_document.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDriveService extends GoogleDriveSyncService {
  bool fakeConnected;
  drive.DriveApi? fakeApi;
  Future<SyncResult?> Function(
    List<InkDocument> docs,
    SyncMode mode,
    Set<String>? targetDocIds,
  )? syncHandler;

  _FakeDriveService({
    this.fakeConnected = true,
    this.fakeApi,
    this.syncHandler,
  }) : super(tokenStore: InMemoryTokenStore());

  @override
  bool get isConnected => fakeConnected;

  @override
  Future<drive.DriveApi?> authenticate({bool forceRefresh = false}) async {
    return fakeApi;
  }

  @override
  Future<SyncResult?> runTwoWaySyncWithAutoRefresh(
    List<InkDocument> localDocs, {
    SyncMode mode = SyncMode.twoWay,
    Set<String>? targetDocIds,
  }) async {
    final handler = syncHandler;
    if (handler != null) {
      return handler(localDocs, mode, targetDocIds);
    }
    return super.runTwoWaySyncWithAutoRefresh(
      localDocs,
      mode: mode,
      targetDocIds: targetDocIds,
    );
  }
}

http.Response _jsonResponse(Object body, [int status = 200]) {
  return http.Response(
    jsonEncode(body),
    status,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
        onSyncApplied: (_, __) async {},
        debounceDuration: const Duration(milliseconds: 50),
      );
      addTearDown(queue.dispose);

      await queue.loadPreferences();
      expect(queue.badgeState, SyncBadgeState.disconnected);
      expect(queue.autoSyncEnabled, isTrue);

      await queue.setAutoSyncEnabled(false);
      expect(queue.autoSyncEnabled, isFalse);
    });

    test('uses 2500ms default debounce and tiered quiet notifications',
        () async {
      SharedPreferences.setMockInitialValues({});
      final osAlerts = <InkNotification>[];
      final notifications = NotificationService(
        initialOsAlerts: true,
        osDispatcher: (n) async => osAlerts.add(n),
      );
      addTearDown(notifications.dispose);

      String? openedConflictId;
      var reconnectTapped = false;
      SyncMode? lastMode;
      SyncResult? nextResult;
      final fakeService = _FakeDriveService(
        syncHandler: (docs, mode, targetDocIds) async {
          lastMode = mode;
          return nextResult;
        },
      );

      final queue = DriveSyncQueue(
        driveService: fakeService,
        getDocuments: () async => [makeDoc()],
        onSyncApplied: (_, __) async {},
        notifications: notifications,
        onOpenConflictCopy: (id) => openedConflictId = id,
        onReconnectRequested: () => reconnectTapped = true,
      );
      addTearDown(queue.dispose);

      expect(queue.debounceDuration, const Duration(milliseconds: 2500));

      // 1. Routine push -> ZERO toast popup!
      nextResult = SyncResult(
        documents: [makeDoc()],
        summary: 'Synced: 1 pushed, 0 pulled, 0 conflicts',
        pushed: 1,
        syncedAt: DateTime.utc(2026, 12, 2),
        mode: SyncMode.pushOnly,
      );
      await queue.flushNow(interactive: false, mode: SyncMode.pushOnly);
      expect(lastMode, SyncMode.pushOnly);
      expect(notifications.activeNotifications, isEmpty);
      expect(queue.badgeState, SyncBadgeState.synced);

      // 2. Pulled notes -> 1 compact toast ("Synced N notes from Drive", 3s)
      nextResult = SyncResult(
        documents: [makeDoc()],
        summary: 'Synced: 0 pushed, 2 pulled, 0 conflicts',
        pulled: 2,
        pulledDocIds: const {'doc-1'},
        syncedAt: DateTime.utc(2026, 12, 2),
      );
      await queue.flushNow(interactive: false, mode: SyncMode.twoWay);
      expect(lastMode, SyncMode.twoWay);
      expect(notifications.activeNotifications, hasLength(1));
      expect(
        notifications.activeNotifications.single.message,
        'Synced 2 notes from Drive',
      );
      expect(
        notifications.activeNotifications.single.duration,
        const Duration(seconds: 3),
      );

      // 3. Conflict copy -> warning toast with Open Copy action
      final conflictDoc = makeDoc(id: 'conflict-42', title: 'notes (conflict)');
      nextResult = SyncResult(
        documents: [makeDoc(), conflictDoc],
        summary: 'Synced: 0 pushed, 0 pulled, 1 conflicts',
        conflicts: 1,
        conflictCopies: [conflictDoc],
        conflictCopyId: 'conflict-42',
        syncedAt: DateTime.utc(2026, 12, 2),
      );
      await queue.flushNow(interactive: true, mode: SyncMode.twoWay);
      final conflictNotif = notifications.activeNotifications.single;
      expect(conflictNotif.severity, NotificationSeverity.warning);
      expect(conflictNotif.actionLabel, 'Open Copy');
      conflictNotif.onAction?.call();
      expect(openedConflictId, 'conflict-42');

      // 4. Auth expired -> error toast with Reconnect action + OS alert when unfocused
      notifications.setWindowFocused(false);
      fakeService.fakeConnected = false;
      fakeService.syncHandler = (docs, mode, targetDocIds) async => null;
      fakeService.fakeConnected = true;
      fakeService.syncHandler = (docs, mode, targetDocIds) async {
        fakeService.fakeConnected = false;
        return null;
      };
      await queue.flushNow(interactive: false, mode: SyncMode.twoWay);
      final authNotif = notifications.activeNotifications.single;
      expect(authNotif.severity, NotificationSeverity.error);
      expect(authNotif.actionLabel, 'Reconnect');
      authNotif.onAction?.call();
      expect(reconnectTapped, isTrue);
      expect(queue.badgeState, SyncBadgeState.error);
      await Future<void>.delayed(Duration.zero);
      expect(osAlerts.map((n) => n.title), contains('Drive Session Expired'));
    });

    test(
        'dirty re-queue during in-flight sync stays pending and schedules follow-up pushOnly',
        () async {
      SharedPreferences.setMockInitialValues({});
      final calls = <({SyncMode mode, Set<String>? targets})>[];
      final firstCompleter = Completer<SyncResult>();
      var callCount = 0;

      final fakeService = _FakeDriveService(
        syncHandler: (docs, mode, targetDocIds) async {
          callCount++;
          calls.add((mode: mode, targets: targetDocIds));
          if (callCount == 1) return firstCompleter.future;
          return SyncResult(
            documents: docs,
            summary: 'Synced: 1 pushed, 0 pulled, 0 conflicts',
            pushed: 1,
            syncedAt: DateTime.utc(2026, 12, 2),
            mode: mode,
          );
        },
      );

      final appliedSnapshots = <String>[];
      var liveContent = '# A';
      final queue = DriveSyncQueue(
        driveService: fakeService,
        getDocuments: () async => [makeDoc(content: liveContent)],
        onSyncApplied: (result, snap) async {
          appliedSnapshots.add(snap.single.content);
        },
        debounceDuration: const Duration(milliseconds: 25),
      );
      addTearDown(queue.dispose);

      queue.scheduleSaveSync(docId: 'doc-1');
      final inFlight = queue.flushNow(
        interactive: false,
        mode: SyncMode.pushOnly,
      );
      await Future<void>.delayed(Duration.zero);
      expect(queue.isSyncing, isTrue);

      // User types B while sync for A is in-flight!
      liveContent = '# A + B';
      queue.scheduleSaveSync(docId: 'doc-1');

      firstCompleter.complete(
        SyncResult(
          documents: [makeDoc(content: '# A')],
          summary: 'Synced: 1 pushed, 0 pulled, 0 conflicts',
          pushed: 1,
          syncedAt: DateTime.utc(2026, 12, 2),
          mode: SyncMode.pushOnly,
        ),
      );
      await inFlight;

      // Must NOT flash synced while dirty edits remain!
      expect(queue.badgeState, SyncBadgeState.pending);
      expect(queue.dirtyDocIds, contains('doc-1'));
      expect(appliedSnapshots.first, '# A');

      // Follow-up pushOnly fires automatically
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(calls, hasLength(2));
      expect(calls[1].mode, SyncMode.pushOnly);
      expect(calls[1].targets, contains('doc-1'));
      expect(appliedSnapshots.last, '# A + B');
      expect(queue.badgeState, SyncBadgeState.synced);
      expect(queue.dirtyDocIds, isEmpty);
    });
  });

  group('GoogleDriveSyncService push guards, rename & name checks', () {
    test(
        'pushOnly with known driveFileId fetches single file metadata instead of folder listing',
        () async {
      final requests = <String>[];
      const base = '# Old';
      const edited = '# New edit';
      final client = MockClient((req) async {
        requests.add('${req.method} ${req.url.path}');
        if (req.url.path.endsWith('/about')) {
          return _jsonResponse({
            'user': {'emailAddress': 'dev@inkmd.test'}
          });
        }
        if (req.method == 'GET' && req.url.path.endsWith('/files/f1')) {
          return _jsonResponse({
            'id': 'f1',
            'name': 'notes.md',
            'modifiedTime': '2026-12-01T10:00:00.000Z',
            'md5Checksum': computeMd5Checksum(base),
            'trashed': false,
          });
        }
        if (req.method == 'GET' && req.url.path.endsWith('/drive/v3/files')) {
          return _jsonResponse({
            'files': [
              {'id': 'folder-1'}
            ]
          });
        }
        if (req.method == 'PATCH' && req.url.path.endsWith('/files/f1')) {
          return _jsonResponse({
            'id': 'f1',
            'name': 'notes.md',
            'modifiedTime': '2026-12-01T12:00:00.000Z',
            'md5Checksum': computeMd5Checksum(edited),
          });
        }
        return _jsonResponse({});
      });

      final service = GoogleDriveSyncService(
        httpClient: client,
        tokenStore: InMemoryTokenStore(),
      );
      final local = makeDoc(
        content: edited,
        driveFileId: 'f1',
        lastSyncedAt: DateTime.utc(2026, 12, 1, 10),
        syncedHash: InkDocument.computeContentHash(base),
        updatedAt: DateTime.utc(2026, 12, 1, 12),
      );
      final result = await service.runTwoWaySync(
        drive.DriveApi(client),
        [local],
        mode: SyncMode.pushOnly,
        targetDocIds: {'doc-1'},
      );
      expect(result.pushed, 1);
      expect(result.conflicts, 0);
      expect(
        result.documents.single.syncedHash,
        InkDocument.computeContentHash(edited),
      );
      // Used single-file GET /files/f1 before folder lookup for upload
      expect(requests, contains('GET /drive/v3/files/f1'));
    });

    test(
        'same-name uploadNew race dedups identical MD5 and conflicts on divergent content',
        () async {
      const sameText = '# Identical';
      var createCalls = 0;
      final clientIdentical = MockClient((req) async {
        if (req.url.path.endsWith('/about')) {
          return _jsonResponse({
            'user': {'emailAddress': 'dev@inkmd.test'}
          });
        }
        if (req.method == 'GET' && req.url.path.endsWith('/drive/v3/files')) {
          final q = req.url.queryParameters['q'] ?? '';
          if (q.contains('mimeType=')) {
            return _jsonResponse({
              'files': [
                {'id': 'folder-1'}
              ]
            });
          }
          return _jsonResponse({
            'files': [
              {
                'id': 'remote-existing',
                'name': 'notes.md',
                'modifiedTime': '2026-12-01T10:05:00.000Z',
                'md5Checksum': computeMd5Checksum(sameText),
                'trashed': false,
              }
            ]
          });
        }
        if (req.method == 'POST') {
          createCalls++;
        }
        return _jsonResponse({});
      });

      final service1 = GoogleDriveSyncService(
        httpClient: clientIdentical,
        tokenStore: InMemoryTokenStore(),
      );
      final dedupRes = await service1.runTwoWaySync(
        drive.DriveApi(clientIdentical),
        [makeDoc(content: sameText)],
        mode: SyncMode.pushOnly,
      );
      expect(createCalls, 0);
      expect(dedupRes.conflicts, 0);
      expect(dedupRes.documents.single.driveFileId, 'remote-existing');

      // Now divergent content on the same filename
      final clientDivergent = MockClient((req) async {
        if (req.url.path.endsWith('/about')) {
          return _jsonResponse({
            'user': {'emailAddress': 'dev@inkmd.test'}
          });
        }
        if (req.method == 'GET' && req.url.path.endsWith('/drive/v3/files')) {
          final q = req.url.queryParameters['q'] ?? '';
          if (q.contains('mimeType=')) {
            return _jsonResponse({
              'files': [
                {'id': 'folder-1'}
              ]
            });
          }
          return _jsonResponse({
            'files': [
              {
                'id': 'remote-existing',
                'name': 'notes.md',
                'modifiedTime': '2026-12-01T10:05:00.000Z',
                'md5Checksum': computeMd5Checksum('# Phone draft'),
                'trashed': false,
              }
            ]
          });
        }
        if (req.method == 'GET' &&
            req.url.path.endsWith('/files/remote-existing') &&
            req.url.queryParameters['alt'] == 'media') {
          return http.Response(
            '# Phone draft',
            200,
            headers: const {'content-type': 'text/markdown; charset=utf-8'},
          );
        }
        if (req.method == 'PATCH' &&
            req.url.path.endsWith('/files/remote-existing')) {
          return _jsonResponse({
            'id': 'remote-existing',
            'name': 'notes.md',
            'modifiedTime': '2026-12-01T10:06:00.000Z',
            'md5Checksum': computeMd5Checksum('# Desktop draft'),
          });
        }
        return _jsonResponse({});
      });

      final service2 = GoogleDriveSyncService(
        httpClient: clientDivergent,
        tokenStore: InMemoryTokenStore(),
      );
      final conflictRes = await service2.runTwoWaySync(
        drive.DriveApi(clientDivergent),
        [makeDoc(content: '# Desktop draft')],
        mode: SyncMode.pushOnly,
      );
      expect(
        conflictRes.conflicts,
        1,
        reason: 'errors=${conflictRes.errors} summary=${conflictRes.summary}',
      );
      expect(conflictRes.conflictCopies, hasLength(1));
      expect(conflictRes.conflictCopies.single.content, '# Phone draft');
      expect(conflictRes.conflictCopyId, conflictRes.conflictCopies.single.id);
      final localAfter =
          conflictRes.documents.firstWhere((d) => d.id == 'doc-1');
      expect(localAfter.content, '# Desktop draft');
      expect(localAfter.driveFileId, 'remote-existing');
    });

    test(
        'uploadUpdate pre-upload guard catches concurrent remote edit and creates conflict copy',
        () async {
      const base = '# Base';
      const localEdit = '# Desktop edit';
      const remoteEdit = '# Phone edit';
      var listCalls = 0;

      final client = MockClient((req) async {
        if (req.url.path.endsWith('/about')) {
          return _jsonResponse({
            'user': {'emailAddress': 'dev@inkmd.test'}
          });
        }
        if (req.method == 'GET' && req.url.path.endsWith('/drive/v3/files')) {
          listCalls++;
          final q = req.url.queryParameters['q'] ?? '';
          if (q.contains('mimeType=')) {
            return _jsonResponse({
              'files': [
                {'id': 'folder-1'}
              ]
            });
          }
          return _jsonResponse({
            'files': [
              {
                'id': 'f-shared',
                'name': 'notes.md',
                'modifiedTime': '2026-12-01T10:00:00.000Z',
                'md5Checksum': computeMd5Checksum(base),
                'trashed': false,
              }
            ]
          });
        }
        if (req.method == 'GET' && req.url.path.endsWith('/files/f-shared')) {
          if (req.url.queryParameters['alt'] == 'media') {
            return http.Response(
              remoteEdit,
              200,
              headers: const {'content-type': 'text/markdown; charset=utf-8'},
            );
          }
          // Concurrent remote edit landed between list and upload!
          return _jsonResponse({
            'id': 'f-shared',
            'name': 'notes.md',
            'modifiedTime': '2026-12-01T12:30:00.000Z',
            'md5Checksum': computeMd5Checksum(remoteEdit),
            'trashed': false,
          });
        }
        if (req.method == 'PATCH' && req.url.path.endsWith('/files/f-shared')) {
          return _jsonResponse({
            'id': 'f-shared',
            'name': 'notes.md',
            'modifiedTime': '2026-12-01T12:31:00.000Z',
            'md5Checksum': computeMd5Checksum(localEdit),
          });
        }
        return _jsonResponse({});
      });

      final service = GoogleDriveSyncService(
        httpClient: client,
        tokenStore: InMemoryTokenStore(),
      );
      final local = makeDoc(
        content: localEdit,
        driveFileId: 'f-shared',
        lastSyncedAt: DateTime.utc(2026, 12, 1, 10),
        syncedHash: InkDocument.computeContentHash(base),
        updatedAt: DateTime.utc(2026, 12, 1, 12),
      );
      final res = await service.runTwoWaySync(
        drive.DriveApi(client),
        [local],
        mode: SyncMode.twoWay,
      );
      expect(listCalls, greaterThanOrEqualTo(2));
      expect(
        res.conflicts,
        1,
        reason: 'errors=${res.errors} summary=${res.summary}',
      );
      expect(res.conflictCopies.single.content, remoteEdit);
      final updatedLocal = res.documents.firstWhere((d) => d.id == 'doc-1');
      expect(updatedLocal.content, localEdit);
      expect(
        updatedLocal.syncedHash,
        InkDocument.computeContentHash(localEdit),
      );
    });

    test('checkRemoteNameExists and renameRemoteFile respect exclude and ext',
        () async {
      String? patchedName;
      final client = MockClient((req) async {
        if (req.method == 'GET' && req.url.path.endsWith('/drive/v3/files')) {
          final q = req.url.queryParameters['q'] ?? '';
          if (q.contains('mimeType=')) {
            return _jsonResponse({
              'files': [
                {'id': 'folder-1'}
              ]
            });
          }
          return _jsonResponse({
            'files': [
              {
                'id': 'f-existing',
                'name': 'Roadmap.markdown',
                'modifiedTime': '2026-12-01T10:00:00.000Z',
                'trashed': false,
              }
            ]
          });
        }
        if (req.method == 'GET' && req.url.path.endsWith('/files/f-existing')) {
          return _jsonResponse({
            'id': 'f-existing',
            'name': 'Roadmap.markdown',
            'modifiedTime': '2026-12-01T10:00:00.000Z',
            'trashed': false,
          });
        }
        if (req.method == 'PATCH' &&
            req.url.path.endsWith('/files/f-existing')) {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          patchedName = body['name'] as String?;
          return _jsonResponse({'id': 'f-existing', 'name': patchedName});
        }
        return _jsonResponse({});
      });

      final service = _FakeDriveService(
        fakeConnected: true,
        fakeApi: drive.DriveApi(client),
      );
      expect(
        await service.checkRemoteNameExists('roadmap'),
        'Roadmap.markdown',
      );
      expect(
        await service.checkRemoteNameExists(
          'roadmap',
          excludeDriveFileId: 'f-existing',
        ),
        isNull,
      );
      expect(await service.checkRemoteNameExists('unique-note'), isNull);

      final renamed = await service.renameRemoteFile('f-existing', 'Q1 Plan');
      expect(renamed, isTrue);
      expect(patchedName, 'Q1 Plan.markdown');

      // Disconnected gracefully returns null / false
      service.fakeConnected = false;
      expect(await service.checkRemoteNameExists('roadmap'), isNull);
      expect(await service.renameRemoteFile('f-existing', 'Other'), isFalse);
    });
  });

  group('BackgroundSyncWorker & PermissionService', () {
    test('PermissionService and BackgroundSyncWorker no-op cleanly off-Android',
        () async {
      final perms = PermissionService(isAndroidOverride: false);
      final status = await perms.getPermissionStatus();
      expect(status.storageGranted, isTrue);
      expect(status.notificationsGranted, isTrue);
      expect(await perms.requestIgnoreBatteryOptimizations(), isFalse);

      // Android 13+ uses SAF rather than legacy storage permission
      const permChannel = MethodChannel(PermissionService.channelName);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(permChannel, (call) async {
        if (call.method == 'getPermissionStatus') {
          return {
            'storageGranted': false,
            'isAndroid13Plus': true,
            'notificationsGranted': false,
            'ignoringBatteryOptimizations': false,
          };
        }
        return true;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(permChannel, null);
      });
      final androidPerms = PermissionService(
        channel: permChannel,
        isAndroidOverride: true,
      );
      expect(
          (await androidPerms.getPermissionStatus())
              .shouldUseSafDirectoryPicker,
          isTrue);
      expect(await androidPerms.requestStoragePermission(), isFalse);
      expect(await androidPerms.requestNotificationPermission(), isTrue);

      final service = _FakeDriveService(fakeConnected: false);
      final queue = DriveSyncQueue(
        driveService: service,
        getDocuments: () async => const <InkDocument>[],
        onSyncApplied: (_, __) async {},
      );
      addTearDown(queue.dispose);
      final worker = BackgroundSyncWorker(
        syncQueue: queue,
        interval: const Duration(minutes: 15),
        isAndroidOverride: false,
      );
      addTearDown(worker.dispose);
      worker.start();
      expect(worker.isRunning, isTrue);
      expect(await worker.scheduleAndroidBackgroundSync(), isFalse);
      worker.stop();
      expect(worker.isRunning, isFalse);
    });
  });
}
