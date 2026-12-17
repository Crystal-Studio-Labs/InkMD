import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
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
  static const _desktopClientSecret =
      String.fromEnvironment('GOOGLE_CLIENT_SECRET', defaultValue: '');

  final http.Client? _httpClient;
  final String? _desktopClientIdOverride;
  final String? _desktopClientSecretOverride;
  final Future<void> Function(Uri authUri)? _urlLauncher;

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: [drive.DriveApi.driveFileScope],
  );

  // Kept in memory only—never persisted plaintext to disk
  String? _sessionDesktopToken;
  String? _lastError;
  String? _lastStatus;

  GoogleDriveSyncService({
    http.Client? httpClient,
    String? desktopClientIdOverride,
    String? desktopClientSecretOverride,
    Future<void> Function(Uri authUri)? urlLauncher,
  })  : _httpClient = httpClient,
        _desktopClientIdOverride = desktopClientIdOverride,
        _desktopClientSecretOverride = desktopClientSecretOverride,
        _urlLauncher = urlLauncher;

  String get _effectiveClientId => _desktopClientIdOverride ?? _desktopClientId;
  String get _effectiveClientSecret =>
      _desktopClientSecretOverride ?? _desktopClientSecret;

  bool get isDesktopLoopback =>
      !kIsWeb && (Platform.isLinux || Platform.isWindows);

  bool get isDesktopConfigured =>
      !isDesktopLoopback || _effectiveClientId.isNotEmpty;

  bool get isConnected =>
      _sessionDesktopToken != null || _googleSignIn.currentUser != null;

  String? get connectedEmail => _googleSignIn.currentUser?.email;
  String? get lastError => _lastError;
  String? get lastStatus => _lastStatus;

  Future<drive.DriveApi?> authenticate() async {
    _lastError = null;
    _lastStatus = null;
    try {
      if (isDesktopLoopback) {
        final token = _sessionDesktopToken ?? await _authenticateDesktopPkce();
        if (token == null) {
          _lastStatus = 'Sign-in cancelled';
          return null;
        }
        _lastStatus = 'Connected to Google Drive';
        return drive.DriveApi(_BearerAuthClient({'Authorization': 'Bearer $token'}));
      }

      final account = await _googleSignIn.signIn();
      if (account == null) {
        _lastStatus = 'Sign-in cancelled';
        return null;
      }
      final headers = await account.authHeaders;
      _lastStatus = 'Connected to Google Drive';
      return drive.DriveApi(_BearerAuthClient(headers));
    } catch (e) {
      _lastError = e.toString().replaceFirst('Bad state: ', '');
      rethrow;
    }
  }

  Future<void> signOut() async {
    _sessionDesktopToken = null;
    _lastError = null;
    _lastStatus = 'Disconnected Google Drive';
    if (!isDesktopLoopback) {
      await _googleSignIn.signOut();
    }
  }

  @visibleForTesting
  Future<String?> authenticateDesktopPkceForTest() => _authenticateDesktopPkce();

  Future<void> _writeLoopbackHtmlResponse(
    HttpRequest request, {
    required int statusCode,
    required String title,
    required String message,
    required bool isError,
  }) async {
    final safeTitle = const HtmlEscape(HtmlEscapeMode.element).convert(title);
    final safeMessage = const HtmlEscape(HtmlEscapeMode.element).convert(message);
    final color = isError ? '#f87171' : '#e5e5e5';
    request.response
      ..statusCode = statusCode
      ..headers.contentType = ContentType.html
      ..headers.set(HttpHeaders.connectionHeader, 'close')
      ..write(
        '<html><body style="background:#121212;color:$color;font-family:sans-serif;padding:40px">'
        '<h2>$safeTitle</h2><p>$safeMessage</p></body></html>',
      );
    await request.response.close();
  }

  String? _extractOAuthErrorDescription(String responseBody) {
    try {
      final decoded = jsonDecode(responseBody);
      if (decoded is Map<String, dynamic>) {
        final desc = decoded['error_description'] as String?;
        final err = decoded['error'] as String?;
        if (desc != null && desc.trim().isNotEmpty) {
          return err != null && err.trim().isNotEmpty
              ? '${err.trim()}: ${desc.trim()}'
              : desc.trim();
        }
        if (err != null && err.trim().isNotEmpty) {
          return err.trim();
        }
      }
    } catch (_) {
      // Non-JSON response body
    }
    return null;
  }

  Future<String?> _authenticateDesktopPkce() async {
    final clientId = _effectiveClientId;
    final clientSecret = _effectiveClientSecret;
    if (clientId.isEmpty) {
      throw StateError(
        'Desktop OAuth requires --dart-define=GOOGLE_CLIENT_ID=<client-id>.apps.googleusercontent.com',
      );
    }

    final verifier = _randomUrlSafeString(64);
    final challenge = base64UrlEncode(sha256.convert(utf8.encode(verifier)).bytes)
        .replaceAll('=', '');
    final expectedState = _randomUrlSafeString(32);

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final ownClient = _httpClient == null ? http.Client() : null;
    final client = _httpClient ?? ownClient!;

    try {
      final redirectUri = 'http://127.0.0.1:${server.port}/callback';
      final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
        'client_id': clientId,
        'redirect_uri': redirectUri,
        'response_type': 'code',
        'scope': drive.DriveApi.driveFileScope,
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'state': expectedState,
      });

      Future<String?> handleCallbackLoop() async {
        await for (final request in server) {
          final path = request.uri.path;
          if (path == '/favicon.ico') {
            request.response
              ..statusCode = HttpStatus.noContent
              ..headers.set(HttpHeaders.connectionHeader, 'close');
            await request.response.close();
            continue;
          }

          if (path != '/callback') {
            request.response
              ..statusCode = HttpStatus.notFound
              ..headers.set(HttpHeaders.connectionHeader, 'close');
            await request.response.close();
            continue;
          }

          final params = request.uri.queryParameters;
          final oauthError = params['error'];
          if (oauthError != null && oauthError.isNotEmpty) {
            final errorDescription = params['error_description'];
            final message = (errorDescription != null && errorDescription.trim().isNotEmpty)
                ? '$oauthError: ${errorDescription.trim()}'
                : oauthError;
            await _writeLoopbackHtmlResponse(
              request,
              statusCode: HttpStatus.badRequest,
              title: 'Authorization Failed',
              message: message,
              isError: true,
            );
            throw StateError('Google sign-in failed: $message');
          }

          final callbackState = params['state'];
          final code = params['code'];
          final valid = callbackState == expectedState && code != null && code.isNotEmpty;
          if (!valid) {
            await _writeLoopbackHtmlResponse(
              request,
              statusCode: HttpStatus.badRequest,
              title: 'Authorization Failed',
              message: 'Invalid or expired OAuth state.',
              isError: true,
            );
            throw StateError('OAuth state verification failed or cancelled.');
          }

          final tokenBody = <String, String>{
            'client_id': clientId,
            if (clientSecret.isNotEmpty) 'client_secret': clientSecret,
            'code': code,
            'code_verifier': verifier,
            'grant_type': 'authorization_code',
            'redirect_uri': redirectUri,
          };

          final http.Response tokenRes;
          try {
            tokenRes = await client
                .post(
                  Uri.https('oauth2.googleapis.com', '/token'),
                  body: tokenBody,
                )
                .timeout(const Duration(seconds: 20));
          } catch (e) {
            await _writeLoopbackHtmlResponse(
              request,
              statusCode: HttpStatus.badGateway,
              title: 'Authorization Failed',
              message: 'Unable to reach Google OAuth token endpoint: $e',
              isError: true,
            );
            throw StateError('OAuth token exchange failed: $e');
          }

          if (tokenRes.statusCode != 200) {
            final detail = _extractOAuthErrorDescription(tokenRes.body);
            final message = detail != null
                ? 'OAuth token exchange failed (${tokenRes.statusCode}): $detail'
                : 'OAuth token exchange failed (${tokenRes.statusCode})';
            await _writeLoopbackHtmlResponse(
              request,
              statusCode: HttpStatus.badRequest,
              title: 'Authorization Failed',
              message: message,
              isError: true,
            );
            throw StateError(message);
          }

          final decoded = jsonDecode(tokenRes.body);
          if (decoded is! Map<String, dynamic>) {
            await _writeLoopbackHtmlResponse(
              request,
              statusCode: HttpStatus.badGateway,
              title: 'Authorization Failed',
              message: 'Unexpected response format from Google OAuth.',
              isError: true,
            );
            throw StateError('Unexpected token response format from Google OAuth.');
          }

          final accessToken = decoded['access_token'] as String?;
          if (accessToken == null || accessToken.isEmpty) {
            final detail = _extractOAuthErrorDescription(tokenRes.body) ??
                'Google OAuth response did not include an access_token.';
            await _writeLoopbackHtmlResponse(
              request,
              statusCode: HttpStatus.badRequest,
              title: 'Authorization Failed',
              message: detail,
              isError: true,
            );
            throw StateError(detail);
          }

          _sessionDesktopToken = accessToken;
          await _writeLoopbackHtmlResponse(
            request,
            statusCode: HttpStatus.ok,
            title: 'InkMD Connected',
            message: 'You can close this tab and return to InkMD.',
            isError: false,
          );
          return accessToken;
        }
        throw StateError('OAuth loopback server closed before receiving callback.');
      }

      final callbackFuture = handleCallbackLoop().timeout(const Duration(seconds: 120));
      // Prevent unhandled async errors if launcher throws before callbackFuture is awaited
      unawaited(callbackFuture.then<void>((_) {}, onError: (_) {}));

      if (_urlLauncher != null) {
        await _urlLauncher(authUri);
      } else {
        await launchUrl(authUri, mode: LaunchMode.externalApplication);
      }

      return await callbackFuture;
    } finally {
      ownClient?.close();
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
    _lastError = null;
    try {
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

      final summary = 'Synced: $pushed pushed, $pulled pulled, $conflicts conflicts preserved';
      _lastStatus = summary;
      return SyncResult(
        documents: resultDocs,
        summary: summary,
      );
    } catch (e) {
      _lastError = e.toString().replaceFirst('Bad state: ', '');
      rethrow;
    }
  }
}
