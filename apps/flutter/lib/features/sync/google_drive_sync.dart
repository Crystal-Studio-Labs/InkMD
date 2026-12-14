import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../vault/ink_document.dart';
import 'sync_reconciler.dart';

String escapeDriveQueryValue(String value) {
  return value.replaceAll('\\', '\\\\').replaceAll("'", "\\'");
}

String sanitizeDriveFilename(String name) {
  final stripped = name
      .replaceAll(RegExp(r'\.md$', caseSensitive: false), '')
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_')
      .replaceAll(RegExp(r'\.{2,}'), '_')
      .trim();
  return stripped.isEmpty ? 'untitled' : stripped;
}

class _BearerAuthClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _inner = http.Client();

  _BearerAuthClient(this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return _inner.send(request..headers.addAll(_headers));
  }
}

class SyncResult {
  final List<InkDocument> documents;
  final String summary;

  const SyncResult({required this.documents, required this.summary});
}

class GoogleDriveSyncService {
  static const _folderName = 'InkMD';
  static const _desktopClientId =
      String.fromEnvironment('GOOGLE_CLIENT_ID', defaultValue: '');

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: [drive.DriveApi.driveFileScope],
  );

  // Kept in memory only—never persisted plaintext to disk
  String? _sessionDesktopToken;

  bool get isDesktopLoopback =>
      !kIsWeb && (Platform.isLinux || Platform.isWindows);

  bool get isDesktopConfigured =>
      !isDesktopLoopback || _desktopClientId.isNotEmpty;

  bool get isConnected =>
      _sessionDesktopToken != null || _googleSignIn.currentUser != null;

  String? get connectedEmail => _googleSignIn.currentUser?.email;

  Future<drive.DriveApi?> authenticate() async {
    if (isDesktopLoopback) {
      final token = _sessionDesktopToken ?? await _authenticateDesktopPkce();
      if (token == null) return null;
      return drive.DriveApi(_BearerAuthClient({'Authorization': 'Bearer $token'}));
    }

    final account = await _googleSignIn.signIn();
    if (account == null) return null;
    final headers = await account.authHeaders;
    return drive.DriveApi(_BearerAuthClient(headers));
  }

  Future<void> signOut() async {
    _sessionDesktopToken = null;
    if (!isDesktopLoopback) {
      await _googleSignIn.signOut();
    }
  }

  Future<String?> _authenticateDesktopPkce() async {
    if (_desktopClientId.isEmpty) {
      throw StateError(
        'Desktop OAuth requires --dart-define=GOOGLE_CLIENT_ID=<client-id>.apps.googleusercontent.com',
      );
    }

    final verifier = _randomUrlSafeString(64);
    final challenge = base64UrlEncode(sha256.convert(utf8.encode(verifier)).bytes)
        .replaceAll('=', '');
    final expectedState = _randomUrlSafeString(32);

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    try {
      final redirectUri = 'http://127.0.0.1:${server.port}/callback';
      final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
        'client_id': _desktopClientId,
        'redirect_uri': redirectUri,
        'response_type': 'code',
        'scope': drive.DriveApi.driveFileScope,
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'state': expectedState,
      });

      await launchUrl(authUri, mode: LaunchMode.externalApplication);

      final request = await server.first.timeout(const Duration(seconds: 120));
      final callbackState = request.uri.queryParameters['state'];
      final code = request.uri.queryParameters['code'];

      final valid = callbackState == expectedState && code != null && code.isNotEmpty;
      request.response
        ..statusCode = valid ? 200 : 400
        ..headers.contentType = ContentType.html
        ..write(
          valid
              ? '<html><body style="background:#121212;color:#e5e5e5;font-family:sans-serif;padding:40px">'
                  '<h2>InkMD Connected</h2><p>You can close this tab and return to InkMD.</p></body></html>'
              : '<html><body style="background:#121212;color:#f87171;font-family:sans-serif;padding:40px">'
                  '<h2>Authorization Failed</h2><p>Invalid or expired OAuth state.</p></body></html>',
        );
      await request.response.close();

      if (!valid) {
        throw StateError('OAuth state verification failed or cancelled.');
      }

      final tokenRes = await http.post(
        Uri.https('oauth2.googleapis.com', '/token'),
        body: {
          'client_id': _desktopClientId,
          'code': code,
          'code_verifier': verifier,
          'grant_type': 'authorization_code',
          'redirect_uri': redirectUri,
        },
      );

      if (tokenRes.statusCode != 200) {
        throw StateError('OAuth token exchange failed (${tokenRes.statusCode})');
      }

      final payload = jsonDecode(tokenRes.body) as Map<String, dynamic>;
      _sessionDesktopToken = payload['access_token'] as String?;
      return _sessionDesktopToken;
    } finally {
      await server.close(force: true);
    }
  }

  String _randomUrlSafeString(int length) {
    final rng = Random.secure();
    final bytes = List<int>.generate(length, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '').substring(0, length);
  }

  Future<String> _ensureFolder(drive.DriveApi api) async {
    final escapedFolder = escapeDriveQueryValue(_folderName);
    final list = await api.files.list(
      q: "name='$escapedFolder' and mimeType='application/vnd.google-apps.folder' and trashed=false",
      spaces: 'drive',
    );
    if (list.files != null && list.files!.isNotEmpty) {
      return list.files!.first.id!;
    }
    final folder = drive.File()
      ..name = _folderName
      ..mimeType = 'application/vnd.google-apps.folder';
    final created = await api.files.create(folder);
    return created.id!;
  }

  Future<List<DriveFileMeta>> _listRemoteFiles(
    drive.DriveApi api,
    String folderId,
  ) async {
    final escapedId = escapeDriveQueryValue(folderId);
    final res = await api.files.list(
      q: "'$escapedId' in parents and trashed=false",
      $fields: 'files(id, name, modifiedTime, md5Checksum)',
      pageSize: 200,
    );
    return (res.files ?? [])
        .where((f) => f.id != null && f.name != null)
        .map(
          (f) => DriveFileMeta(
            id: f.id!,
            name: f.name!,
            modifiedTime: f.modifiedTime ?? DateTime.now().toUtc(),
            md5Checksum: f.md5Checksum,
          ),
        )
        .toList();
  }

  Future<String> _downloadContent(drive.DriveApi api, String fileId) async {
    final media = await api.files.get(
      fileId,
      downloadOptions: drive.DownloadOptions.fullMedia,
    ) as drive.Media;
    final chunks = <int>[];
    await for (final chunk in media.stream) {
      chunks.addAll(chunk);
    }
    return utf8.decode(chunks);
  }

  Future<drive.File> _uploadFile(
    drive.DriveApi api,
    String folderId,
    String title,
    String content, {
    String? existingId,
  }) async {
    final safeName = '${sanitizeDriveFilename(title)}.md';
    final bytes = utf8.encode(content);
    final media = drive.Media(Stream.value(bytes), bytes.length);

    if (existingId != null) {
      return api.files.update(
        drive.File()..name = safeName,
        existingId,
        uploadMedia: media,
        $fields: 'id, name, modifiedTime, md5Checksum',
      );
    }
    final file = drive.File()
      ..name = safeName
      ..parents = [folderId];
    return api.files.create(
      file,
      uploadMedia: media,
      $fields: 'id, name, modifiedTime, md5Checksum',
    );
  }

  Future<SyncResult> runTwoWaySync(
    drive.DriveApi api,
    List<InkDocument> localDocs,
  ) async {
    final folderId = await _ensureFolder(api);
    final remoteFiles = await _listRemoteFiles(api, folderId);
    final ops = reconcileDocuments(localDocs, remoteFiles);

    final resultDocs = <InkDocument>[];
    var pushed = 0;
    var pulled = 0;
    var conflicts = 0;

    for (final op in ops) {
      switch (op.type) {
        case SyncOperationType.noop:
          resultDocs.add(op.localDoc!);
          break;
        case SyncOperationType.uploadNew:
          final meta = await _uploadFile(
            api,
            folderId,
            op.localDoc!.title,
            op.localDoc!.content,
          );
          resultDocs.add(op.localDoc!.copyWith(
            driveFileId: meta.id,
            lastSyncedAt: meta.modifiedTime ?? DateTime.now().toUtc(),
            syncedHash: InkDocument.computeContentHash(op.localDoc!.content),
          ));
          pushed++;
          break;
        case SyncOperationType.uploadUpdate:
          final meta = await _uploadFile(
            api,
            folderId,
            op.localDoc!.title,
            op.localDoc!.content,
            existingId: op.remoteFile!.id,
          );
          resultDocs.add(op.localDoc!.copyWith(
            driveFileId: meta.id,
            lastSyncedAt: meta.modifiedTime ?? DateTime.now().toUtc(),
            syncedHash: InkDocument.computeContentHash(op.localDoc!.content),
          ));
          pushed++;
          break;
        case SyncOperationType.downloadUpdate:
          final content = await _downloadContent(api, op.remoteFile!.id);
          resultDocs.add(op.localDoc!.copyWith(
            content: content,
            updatedAt: op.remoteFile!.modifiedTime,
            driveFileId: op.remoteFile!.id,
            lastSyncedAt: op.remoteFile!.modifiedTime,
            syncedHash: InkDocument.computeContentHash(content),
          ));
          pulled++;
          break;
        case SyncOperationType.downloadNew:
          final content = await _downloadContent(api, op.remoteFile!.id);
          final title = sanitizeDriveFilename(op.remoteFile!.name);
          resultDocs.add(InkDocument(
            id: 'drive-${op.remoteFile!.id}',
            title: title,
            content: content,
            createdAt: op.remoteFile!.modifiedTime,
            updatedAt: op.remoteFile!.modifiedTime,
            driveFileId: op.remoteFile!.id,
            lastSyncedAt: op.remoteFile!.modifiedTime,
            syncedHash: InkDocument.computeContentHash(content),
          ));
          pulled++;
          break;
        case SyncOperationType.conflictKeepBoth:
          final remoteContent = await _downloadContent(api, op.remoteFile!.id);
          final stamp =
              DateTime.now().toUtc().toIso8601String().substring(0, 16).replaceAll(':', '-');
          final baseTitle = sanitizeDriveFilename(op.localDoc!.title);
          resultDocs.add(InkDocument(
            id: 'conflict-${DateTime.now().microsecondsSinceEpoch}',
            title: '$baseTitle (conflict $stamp)',
            content: remoteContent,
            createdAt: DateTime.now().toUtc(),
            updatedAt: DateTime.now().toUtc(),
          ));
          final meta = await _uploadFile(
            api,
            folderId,
            op.localDoc!.title,
            op.localDoc!.content,
            existingId: op.remoteFile!.id,
          );
          resultDocs.add(op.localDoc!.copyWith(
            driveFileId: meta.id,
            lastSyncedAt: meta.modifiedTime ?? DateTime.now().toUtc(),
            syncedHash: InkDocument.computeContentHash(op.localDoc!.content),
          ));
          conflicts++;
          break;
      }
    }

    return SyncResult(
      documents: resultDocs,
      summary: 'Synced: $pushed pushed, $pulled pulled, $conflicts conflicts preserved',
    );
  }
}
