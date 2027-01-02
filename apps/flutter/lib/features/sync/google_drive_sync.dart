import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../../core/filename_utils.dart';
import '../vault/ink_document.dart';
import 'secure_token_store.dart';
import 'sync_reconciler.dart';

export '../../core/filename_utils.dart';
export 'sync_reconciler.dart' show SyncMode;

String escapeDriveQueryValue(String value) {
  return value.replaceAll('\\', '\\\\').replaceAll("'", "\\'");
}

/// Backwards-compatible wrapper delegating to [sanitizeFilename].
String sanitizeDriveFilename(String name) => sanitizeFilename(name);

/// Returns `true` when [error] indicates an expired or revoked Drive OAuth session.
bool isDriveAuthExpiredError(Object? error) {
  if (error == null) return false;
  if (error is drive.DetailedApiRequestError && error.status == 401) {
    return true;
  }
  final lower = error.toString().toLowerCase();
  return lower.contains('invalid_grant') ||
      lower.contains('token expired') ||
      lower.contains('unauthenticated') ||
      lower.contains('invalid credentials') ||
      lower.contains('auth expired') ||
      lower.contains('session expired') ||
      lower.contains('(401)');
}

class _BearerAuthClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _inner;
  final bool _ownsInner;

  _BearerAuthClient(this._headers, {http.Client? inner})
      : _inner = inner ?? http.Client(),
        _ownsInner = inner == null;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _inner.send(request);
  }

  @override
  void close() {
    if (_ownsInner) {
      _inner.close();
    }
    super.close();
  }
}

class SyncResult {
  final List<InkDocument> documents;
  final String summary;
  final int pushed;
  final int pulled;
  final int deleted;
  final int conflicts;
  final int failed;
  final DateTime syncedAt;
  final List<String> errors;
  final Set<String> pulledDocIds;
  final Set<String> purgedTombstoneIds;
  final List<InkDocument> conflictCopies;
  final String? conflictCopyId;
  final SyncMode mode;

  const SyncResult({
    required this.documents,
    required this.summary,
    this.pushed = 0,
    this.pulled = 0,
    this.deleted = 0,
    this.conflicts = 0,
    this.failed = 0,
    required this.syncedAt,
    this.errors = const [],
    this.pulledDocIds = const <String>{},
    this.purgedTombstoneIds = const <String>{},
    this.conflictCopies = const <InkDocument>[],
    this.conflictCopyId,
    this.mode = SyncMode.twoWay,
  });
}

class GoogleDriveSyncService {
  static const _folderName = 'InkMD';
  static const int maxDownloadBytes = 5 * 1024 * 1024; // 5 MB
  static const _desktopClientId =
      String.fromEnvironment('GOOGLE_CLIENT_ID', defaultValue: '');
  static const _desktopClientSecret =
      String.fromEnvironment('GOOGLE_CLIENT_SECRET', defaultValue: '');

  final http.Client? _httpClient;
  final String? _desktopClientIdOverride;
  final String? _desktopClientSecretOverride;
  final Future<void> Function(Uri authUri)? _urlLauncher;
  final SecureTokenStore _tokenStore;

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: [drive.DriveApi.driveFileScope],
  );

  String? _sessionDesktopToken;
  String? _sessionRefreshToken;
  DateTime? _sessionExpiresAt;
  String? _cachedEmail;
  DateTime? _lastSyncedAt;
  bool _mobileWasConnected = false;
  _BearerAuthClient? _activeAuthClient;
  String? _lastError;
  String? _lastStatus;

  GoogleDriveSyncService({
    http.Client? httpClient,
    String? desktopClientIdOverride,
    String? desktopClientSecretOverride,
    Future<void> Function(Uri authUri)? urlLauncher,
    SecureTokenStore? tokenStore,
  })  : _httpClient = httpClient,
        _desktopClientIdOverride = desktopClientIdOverride,
        _desktopClientSecretOverride = desktopClientSecretOverride,
        _urlLauncher = urlLauncher,
        _tokenStore = tokenStore ?? const SharedPrefsTokenStore();

  String get _effectiveClientId => _desktopClientIdOverride ?? _desktopClientId;
  String get _effectiveClientSecret =>
      _desktopClientSecretOverride ?? _desktopClientSecret;

  bool get isDesktopLoopback =>
      !kIsWeb && (Platform.isLinux || Platform.isWindows);

  bool get isDesktopConfigured =>
      !isDesktopLoopback || _effectiveClientId.isNotEmpty;

  bool get isConnected =>
      (_sessionDesktopToken != null && _sessionDesktopToken!.isNotEmpty) ||
      (_sessionRefreshToken != null && _sessionRefreshToken!.isNotEmpty) ||
      _googleSignIn.currentUser != null;

  String? get connectedEmail =>
      _cachedEmail ?? _googleSignIn.currentUser?.email;

  DateTime? get lastSyncedAt => _lastSyncedAt;
  String? get lastError => _lastError;
  String? get lastStatus => _lastStatus;

  bool get _isDesktopTokenExpired {
    final expiry = _sessionExpiresAt;
    if (_sessionDesktopToken == null || _sessionDesktopToken!.isEmpty) {
      return true;
    }
    if (expiry == null) return false;
    return DateTime.now()
        .toUtc()
        .isAfter(expiry.subtract(const Duration(seconds: 60)));
  }

  /// Restores a previously connected Google Drive session without prompting the user.
  ///
  /// - Desktop: loads persisted `refresh_token` / `access_token` and refreshes when expired.
  /// - Android / iOS: calls `signInSilently()` only when the user was previously connected.
  Future<bool> restoreSessionSilently() async {
    final stored = await _readAuthSafely();
    if (stored != null) {
      _cachedEmail = stored.email;
      _lastSyncedAt = stored.lastSyncedAt;
      _mobileWasConnected = stored.wasConnected;
    }

    if (isDesktopLoopback) {
      if (stored == null || !stored.wasConnected) return false;
      _sessionDesktopToken = stored.accessToken;
      _sessionRefreshToken = stored.refreshToken;
      _sessionExpiresAt = stored.expiresAt;

      if (!_isDesktopTokenExpired && _sessionDesktopToken != null) {
        _lastStatus = 'Restored Google Drive session';
        return true;
      }
      if (_sessionRefreshToken != null && _sessionRefreshToken!.isNotEmpty) {
        final refreshed = await refreshAccessToken();
        if (refreshed != null) {
          _lastStatus = 'Restored Google Drive session';
          return true;
        }
      }
      return false;
    }

    if (!_mobileWasConnected) return false;
    try {
      final account = await _googleSignIn.signInSilently();
      if (account == null) return false;
      _cachedEmail = account.email;
      _lastStatus = 'Restored Google Drive session';
      await _persistCurrentAuth(wasConnected: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Refreshes the desktop OAuth access token using the persisted `refresh_token`.
  Future<String?> refreshAccessToken() async {
    final refreshToken = _sessionRefreshToken;
    final clientId = _effectiveClientId;
    if (!isDesktopLoopback ||
        refreshToken == null ||
        refreshToken.isEmpty ||
        clientId.isEmpty) {
      return null;
    }

    final ownClient = _httpClient == null ? http.Client() : null;
    final client = _httpClient ?? ownClient!;
    try {
      final body = <String, String>{
        'client_id': clientId,
        if (_effectiveClientSecret.isNotEmpty)
          'client_secret': _effectiveClientSecret,
        'refresh_token': refreshToken,
        'grant_type': 'refresh_token',
      };

      final res = await client
          .post(
            Uri.https('oauth2.googleapis.com', '/token'),
            body: body,
          )
          .timeout(const Duration(seconds: 20));

      if (res.statusCode != 200) {
        final err = _extractOAuthErrorDescription(res.body);
        _lastError = err ?? 'Token refresh failed (${res.statusCode})';
        if (res.body.contains('invalid_grant')) {
          _sessionDesktopToken = null;
          _sessionRefreshToken = null;
          _sessionExpiresAt = null;
          await _clearAuthSafely();
        }
        return null;
      }

      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) return null;
      final accessToken = decoded['access_token'] as String?;
      if (accessToken == null || accessToken.isEmpty) return null;

      _sessionDesktopToken = accessToken;
      final newRefresh = decoded['refresh_token'] as String?;
      if (newRefresh != null && newRefresh.isNotEmpty) {
        _sessionRefreshToken = newRefresh;
      }
      final expiresIn = decoded['expires_in'];
      if (expiresIn is int && expiresIn > 0) {
        _sessionExpiresAt =
            DateTime.now().toUtc().add(Duration(seconds: expiresIn));
      } else if (expiresIn is num && expiresIn > 0) {
        _sessionExpiresAt =
            DateTime.now().toUtc().add(Duration(seconds: expiresIn.toInt()));
      }
      _extractEmailFromIdToken(decoded['id_token'] as String?);
      await _persistCurrentAuth(wasConnected: true);
      return accessToken;
    } catch (e) {
      _lastError = 'Token refresh error: $e';
      return null;
    } finally {
      ownClient?.close();
    }
  }

  Future<drive.DriveApi?> authenticate({bool forceRefresh = false}) async {
    _lastError = null;
    _lastStatus = null;
    try {
      if (isDesktopLoopback) {
        String? token;
        if (forceRefresh &&
            _sessionRefreshToken != null &&
            _sessionRefreshToken!.isNotEmpty) {
          token = await refreshAccessToken();
        } else if (!_isDesktopTokenExpired && _sessionDesktopToken != null) {
          token = _sessionDesktopToken;
        } else if (_sessionRefreshToken != null &&
            _sessionRefreshToken!.isNotEmpty) {
          token = await refreshAccessToken();
        }

        token ??= await _authenticateDesktopPkce();
        if (token == null) {
          _lastStatus = 'Sign-in cancelled';
          return null;
        }

        final client = _replaceActiveClient({'Authorization': 'Bearer $token'});
        _lastStatus = 'Connected to Google Drive';
        return drive.DriveApi(client);
      }

      var account = _googleSignIn.currentUser;
      if (account == null && _mobileWasConnected && !forceRefresh) {
        account = await _googleSignIn.signInSilently();
      }
      account ??= await _googleSignIn.signIn();
      if (account == null) {
        _lastStatus = 'Sign-in cancelled';
        return null;
      }
      if (forceRefresh) {
        await account.clearAuthCache();
      }
      _cachedEmail = account.email;
      _mobileWasConnected = true;
      await _persistCurrentAuth(wasConnected: true);
      final headers = await account.authHeaders;
      final client = _replaceActiveClient(headers);
      _lastStatus = 'Connected to Google Drive';
      return drive.DriveApi(client);
    } catch (e) {
      _lastError = e.toString().replaceFirst('Bad state: ', '');
      rethrow;
    }
  }

  /// Releases the currently active HTTP auth client to prevent socket/memory leaks.
  void closeActiveClient() {
    _activeAuthClient?.close();
    _activeAuthClient = null;
  }

  _BearerAuthClient _replaceActiveClient(Map<String, String> headers) {
    closeActiveClient();
    final next = _BearerAuthClient(headers, inner: _httpClient);
    _activeAuthClient = next;
    return next;
  }

  Future<void> signOut() async {
    closeActiveClient();
    _sessionDesktopToken = null;
    _sessionRefreshToken = null;
    _sessionExpiresAt = null;
    _cachedEmail = null;
    _lastSyncedAt = null;
    _mobileWasConnected = false;
    _lastError = null;
    _lastStatus = 'Disconnected Google Drive';
    await _clearAuthSafely();
    if (!isDesktopLoopback) {
      try {
        await _googleSignIn.signOut();
      } catch (_) {}
    }
  }

  /// Explicit disconnect alias matching Drive UI & queue terminology.
  Future<void> disconnect() => signOut();

  @visibleForTesting
  Future<String?> authenticateDesktopPkceForTest() =>
      _authenticateDesktopPkce();

  Future<void> _writeLoopbackHtmlResponse(
    HttpRequest request, {
    required int statusCode,
    required String title,
    required String message,
    required bool isError,
  }) async {
    final safeTitle = const HtmlEscape(HtmlEscapeMode.element).convert(title);
    final safeMessage =
        const HtmlEscape(HtmlEscapeMode.element).convert(message);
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

  void _extractEmailFromIdToken(String? idToken) {
    if (idToken == null || idToken.isEmpty) return;
    final parts = idToken.split('.');
    if (parts.length < 2) return;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final payload = jsonDecode(utf8.decode(base64Url.decode(normalized)));
      if (payload is Map<String, dynamic>) {
        final email = payload['email'];
        if (email is String && email.trim().isNotEmpty) {
          _cachedEmail = email.trim();
        }
      }
    } catch (_) {}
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
    final challenge =
        base64UrlEncode(sha256.convert(utf8.encode(verifier)).bytes)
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
        'access_type': 'offline',
        if (_sessionRefreshToken == null || _sessionRefreshToken!.isEmpty)
          'prompt': 'consent',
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
            final message =
                (errorDescription != null && errorDescription.trim().isNotEmpty)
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
          final valid =
              callbackState == expectedState && code != null && code.isNotEmpty;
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
            throw StateError(
              'Unexpected token response format from Google OAuth.',
            );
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
          final refreshToken = decoded['refresh_token'] as String?;
          if (refreshToken != null && refreshToken.isNotEmpty) {
            _sessionRefreshToken = refreshToken;
          }
          final expiresIn = decoded['expires_in'];
          if (expiresIn is int && expiresIn > 0) {
            _sessionExpiresAt =
                DateTime.now().toUtc().add(Duration(seconds: expiresIn));
          } else if (expiresIn is num && expiresIn > 0) {
            _sessionExpiresAt = DateTime.now()
                .toUtc()
                .add(Duration(seconds: expiresIn.toInt()));
          } else {
            _sessionExpiresAt = null;
          }
          _extractEmailFromIdToken(decoded['id_token'] as String?);
          await _persistCurrentAuth(wasConnected: true);

          await _writeLoopbackHtmlResponse(
            request,
            statusCode: HttpStatus.ok,
            title: 'InkMD Connected',
            message: 'You can close this tab and return to InkMD.',
            isError: false,
          );
          // Allow socket flush before closing the loopback listener
          await Future<void>.delayed(const Duration(milliseconds: 120));
          return accessToken;
        }
        throw StateError(
          'OAuth loopback server closed before receiving callback.',
        );
      }

      final callbackFuture =
          handleCallbackLoop().timeout(const Duration(seconds: 120));
      unawaited(callbackFuture.then<void>((_) {}, onError: (_) {}));

      if (_urlLauncher != null) {
        await _urlLauncher(authUri);
      } else {
        final launched = await launchUrl(
          authUri,
          mode: LaunchMode.externalApplication,
        );
        if (!launched) {
          throw StateError(
            'Could not launch the system browser for Google sign-in.',
          );
        }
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

  Future<void> _fetchEmailIfNeeded(drive.DriveApi api) async {
    if (_cachedEmail != null && _cachedEmail!.isNotEmpty) return;
    try {
      // Compatible with least-privilege drive.file scope — zero extra scope required
      final about = await api.about.get($fields: 'user(emailAddress)');
      final email = about.user?.emailAddress;
      if (email != null && email.trim().isNotEmpty) {
        _cachedEmail = email.trim();
        await _persistCurrentAuth(wasConnected: true);
      }
    } catch (_) {
      // Non-fatal; email display stays optional if Drive about endpoint is restricted
    }
  }

  Future<String?> _findFolderId(drive.DriveApi api) async {
    final escapedFolder = escapeDriveQueryValue(_folderName);
    final list = await api.files.list(
      q: "name='$escapedFolder' and mimeType='application/vnd.google-apps.folder' and trashed=false",
      spaces: 'drive',
      $fields: 'files(id)',
      pageSize: 10,
    );
    if (list.files != null && list.files!.isNotEmpty) {
      return list.files!.first.id;
    }
    return null;
  }

  Future<String> _ensureFolder(drive.DriveApi api) async {
    final existing = await _findFolderId(api);
    if (existing != null) return existing;
    final folder = drive.File()
      ..name = _folderName
      ..mimeType = 'application/vnd.google-apps.folder';
    final created = await api.files.create(folder, $fields: 'id');
    return created.id!;
  }

  Future<List<DriveFileMeta>> _listRemoteFiles(
    drive.DriveApi api,
    String folderId,
  ) async {
    final escapedId = escapeDriveQueryValue(folderId);
    final all = <DriveFileMeta>[];
    String? pageToken;

    do {
      final res = await api.files.list(
        q: "'$escapedId' in parents and trashed=false",
        $fields:
            'nextPageToken, files(id, name, modifiedTime, md5Checksum, trashed)',
        pageSize: 200,
        pageToken: pageToken,
      );
      for (final f in res.files ?? const <drive.File>[]) {
        if (f.id == null || f.name == null) continue;
        all.add(
          DriveFileMeta(
            id: f.id!,
            name: f.name!,
            modifiedTime: f.modifiedTime ?? DateTime.now().toUtc(),
            md5Checksum: f.md5Checksum,
            trashed: f.trashed ?? false,
          ),
        );
      }
      pageToken = res.nextPageToken;
    } while (pageToken != null && pageToken.isNotEmpty);

    return all;
  }

  Future<DriveFileMeta?> _fetchSingleFileMeta(
    drive.DriveApi api,
    String fileId,
  ) async {
    try {
      final f = await api.files.get(
        fileId,
        $fields: 'id, name, modifiedTime, md5Checksum, trashed',
      ) as drive.File;
      if (f.id == null || f.name == null) return null;
      return DriveFileMeta(
        id: f.id!,
        name: f.name!,
        modifiedTime: f.modifiedTime ?? DateTime.now().toUtc(),
        md5Checksum: f.md5Checksum,
        trashed: f.trashed ?? false,
      );
    } on drive.DetailedApiRequestError catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  Future<String> _downloadContent(drive.DriveApi api, String fileId) async {
    final media = await api.files.get(
      fileId,
      downloadOptions: drive.DownloadOptions.fullMedia,
    ) as drive.Media;

    final builder = BytesBuilder(copy: false);
    var totalBytes = 0;
    await for (final chunk in media.stream) {
      totalBytes += chunk.length;
      if (totalBytes > maxDownloadBytes) {
        throw StateError(
          'Remote file exceeds 5 MB safety limit and was skipped.',
        );
      }
      builder.add(chunk);
    }
    return utf8.decode(builder.takeBytes(), allowMalformed: true);
  }

  Future<drive.File> _uploadFile(
    drive.DriveApi api,
    String folderId,
    String title,
    String content, {
    String? existingId,
    String? existingName,
  }) async {
    final ext = (existingName != null
            ? extractMarkdownExtension(existingName)
            : extractMarkdownExtension(title)) ??
        '.md';
    final safeBase = sanitizeFilename(
      title,
      fallback: 'untitled',
      stripAnyMarkdownExtension: true,
    );
    final safeName = '$safeBase$ext';
    final bytes = utf8.encode(content);
    final media = drive.Media(Stream<List<int>>.value(bytes), bytes.length);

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

  Future<void> _trashRemoteFile(drive.DriveApi api, String fileId) async {
    await api.files.update(
      drive.File()..trashed = true,
      fileId,
      $fields: 'id, trashed',
    );
  }

  String _formatConflictTimestamp(DateTime nowUtc) {
    final iso = nowUtc.toUtc().toIso8601String();
    // Second-precision stamp: YYYY-MM-DDTHH-MM-SSZ
    final base = iso.length >= 19 ? iso.substring(0, 19) : iso;
    return '${base.replaceAll(':', '-')}Z';
  }

  DriveFileMeta? _matchActiveRemoteByBase(
    List<DriveFileMeta> remoteFiles,
    String title, {
    String? excludeId,
  }) {
    final targetBase = normalizeSyncBaseName(title);
    for (final r in remoteFiles) {
      if (r.trashed) continue;
      if (excludeId != null && r.id == excludeId) continue;
      if (hasSupportedMarkdownExtension(r.name) &&
          normalizeSyncBaseName(r.name) == targetBase) {
        return r;
      }
    }
    return null;
  }

  /// Checks whether another active `.md`/Markdown file with the same normalized
  /// basename already exists inside `InkMD/` on Google Drive.
  ///
  /// Returns the conflicting remote filename if found, or `null` when the name
  /// is available, offline, or Drive cannot be reached.
  Future<String?> checkRemoteNameExists(
    String title, {
    String? excludeDriveFileId,
  }) async {
    if (!isConnected) return null;
    try {
      var api = await authenticate();
      if (api == null) return null;

      try {
        return await _checkRemoteNameExistsWithApi(
          api,
          title,
          excludeDriveFileId: excludeDriveFileId,
        );
      } on drive.DetailedApiRequestError catch (e) {
        if (e.status != 401) rethrow;
        api = await authenticate(forceRefresh: true);
        if (api == null) return null;
        return await _checkRemoteNameExistsWithApi(
          api,
          title,
          excludeDriveFileId: excludeDriveFileId,
        );
      }
    } catch (_) {
      return null;
    } finally {
      closeActiveClient();
    }
  }

  Future<String?> _checkRemoteNameExistsWithApi(
    drive.DriveApi api,
    String title, {
    String? excludeDriveFileId,
  }) async {
    final folderId = await _findFolderId(api);
    if (folderId == null) return null;
    final remoteFiles = await _listRemoteFiles(api, folderId);
    final match = _matchActiveRemoteByBase(
      remoteFiles,
      title,
      excludeId: excludeDriveFileId,
    );
    return match?.name;
  }

  /// Updates the remote filename metadata for a linked Google Drive file,
  /// preserving its existing supported Markdown extension unless [newTitle]
  /// specifies one.
  Future<bool> renameRemoteFile(String driveFileId, String newTitle) async {
    if (driveFileId.trim().isEmpty || !isConnected) return false;
    try {
      var api = await authenticate();
      if (api == null) return false;

      try {
        return await _renameRemoteFileWithApi(api, driveFileId, newTitle);
      } on drive.DetailedApiRequestError catch (e) {
        if (e.status != 401) rethrow;
        api = await authenticate(forceRefresh: true);
        if (api == null) return false;
        return await _renameRemoteFileWithApi(api, driveFileId, newTitle);
      }
    } catch (e) {
      _lastError = e.toString().replaceFirst('Bad state: ', '');
      return false;
    } finally {
      closeActiveClient();
    }
  }

  Future<bool> _renameRemoteFileWithApi(
    drive.DriveApi api,
    String driveFileId,
    String newTitle,
  ) async {
    final current = await _fetchSingleFileMeta(api, driveFileId);
    if (current == null || current.trashed) return false;
    final ext = extractMarkdownExtension(newTitle) ??
        extractMarkdownExtension(current.name) ??
        '.md';
    final safeBase = sanitizeFilename(
      newTitle,
      fallback: 'untitled',
      stripAnyMarkdownExtension: true,
    );
    final safeName = '$safeBase$ext';
    await api.files.update(
      drive.File()..name = safeName,
      driveFileId,
      $fields: 'id, name',
    );
    return true;
  }

  /// Authenticates (silently refreshing on HTTP 401 once), executes sync,
  /// and always releases the temporary HTTP client afterward.
  Future<SyncResult?> runTwoWaySyncWithAutoRefresh(
    List<InkDocument> localDocs, {
    SyncMode mode = SyncMode.twoWay,
    Set<String>? targetDocIds,
  }) async {
    var api = await authenticate();
    if (api == null) return null;

    try {
      return await runTwoWaySync(
        api,
        localDocs,
        mode: mode,
        targetDocIds: targetDocIds,
      );
    } on drive.DetailedApiRequestError catch (e) {
      if (e.status != 401) rethrow;
      api = await authenticate(forceRefresh: true);
      if (api == null) return null;
      return await runTwoWaySync(
        api,
        localDocs,
        mode: mode,
        targetDocIds: targetDocIds,
      );
    } finally {
      closeActiveClient();
    }
  }

  Future<SyncResult> runTwoWaySync(
    drive.DriveApi api,
    List<InkDocument> localDocs, {
    SyncMode mode = SyncMode.twoWay,
    Set<String>? targetDocIds,
  }) async {
    _lastError = null;
    try {
      await _fetchEmailIfNeeded(api);

      List<DriveFileMeta> remoteFiles;
      final freshlyFetchedIds = <String>{};
      var hasFullFolderList = false;
      String? folderId;

      if (mode == SyncMode.pushOnly) {
        final candidates = localDocs.where((local) {
          if (targetDocIds != null && !targetDocIds.contains(local.id)) {
            return false;
          }
          return isDocumentLocallyDirty(local);
        }).toList();

        if (candidates.isEmpty) {
          final syncedAt = _lastSyncedAt ?? DateTime.now().toUtc();
          final summary = 'Synced: 0 pushed, 0 pulled, 0 conflicts';
          _lastStatus = summary;
          return SyncResult(
            documents: const [],
            summary: summary,
            syncedAt: syncedAt,
            mode: mode,
          );
        }

        final allHaveDriveId = candidates.every(
          (doc) => doc.driveFileId != null && doc.driveFileId!.isNotEmpty,
        );

        if (allHaveDriveId) {
          remoteFiles = <DriveFileMeta>[];
          for (final doc in candidates) {
            final meta = await _fetchSingleFileMeta(api, doc.driveFileId!);
            if (meta != null) {
              remoteFiles.add(meta);
              freshlyFetchedIds.add(meta.id);
            }
          }
        } else {
          folderId = await _ensureFolder(api);
          remoteFiles = await _listRemoteFiles(api, folderId);
          hasFullFolderList = true;
        }
      } else {
        folderId = await _ensureFolder(api);
        remoteFiles = await _listRemoteFiles(api, folderId);
        hasFullFolderList = true;
      }

      Future<String> requireFolderId() async {
        folderId ??= await _ensureFolder(api);
        return folderId!;
      }

      final ops = reconcileDocuments(
        localDocs,
        remoteFiles,
        mode: mode,
        targetDocIds: targetDocIds,
      );

      final resultDocs = <InkDocument>[];
      final pulledDocIds = <String>{};
      final purgedTombstoneIds = <String>{};
      final conflictCopies = <InkDocument>[];
      String? firstConflictCopyId;
      final errors = <String>[];
      var pushed = 0;
      var pulled = 0;
      var deleted = 0;
      var conflicts = 0;
      var failed = 0;

      Future<void> handleConflictKeepBoth(
        InkDocument local,
        DriveFileMeta remote,
      ) async {
        final snapshotHash = InkDocument.computeContentHash(local.content);
        final remoteContent = await _downloadContent(api, remote.id);
        final remoteHash = InkDocument.computeContentHash(remoteContent);

        // If MD5 was absent during metadata check but actual content matches,
        // link cleanly without duplicating or clobbering.
        if (remoteHash == snapshotHash) {
          resultDocs.add(local.copyWith(
            driveFileId: remote.id,
            lastSyncedAt: remote.modifiedTime,
            syncedHash: snapshotHash,
            pendingDriveSync: false,
          ));
          return;
        }

        final nowUtc = DateTime.now().toUtc();
        final stamp = _formatConflictTimestamp(nowUtc);
        final baseTitle = sanitizeFilename(
          local.title,
          fallback: 'untitled',
          stripAnyMarkdownExtension: true,
        );
        final conflictDoc = InkDocument(
          id: 'conflict-${nowUtc.microsecondsSinceEpoch}-$conflicts',
          title: '$baseTitle (conflict $stamp)',
          content: remoteContent,
          createdAt: nowUtc,
          updatedAt: nowUtc,
          pendingDriveSync: true,
        );
        resultDocs.add(conflictDoc);
        conflictCopies.add(conflictDoc);
        firstConflictCopyId ??= conflictDoc.id;

        final fid = await requireFolderId();
        final meta = await _uploadFile(
          api,
          fid,
          local.title,
          local.content,
          existingId: remote.id,
          existingName: remote.name,
        );
        resultDocs.add(local.copyWith(
          driveFileId: meta.id,
          lastSyncedAt: meta.modifiedTime ?? nowUtc,
          syncedHash: snapshotHash,
          pendingDriveSync: false,
        ));
        conflicts++;
      }

      for (final op in ops) {
        try {
          switch (op.type) {
            case SyncOperationType.noop:
              if (op.localDoc != null) {
                final local = op.localDoc!;
                final snapshotHash =
                    InkDocument.computeContentHash(local.content);
                resultDocs.add(local.copyWith(
                  driveFileId: local.driveFileId ?? op.remoteFile?.id,
                  lastSyncedAt:
                      op.remoteFile?.modifiedTime ?? local.lastSyncedAt,
                  syncedHash: snapshotHash,
                  pendingDriveSync: false,
                ));
              }
              break;

            case SyncOperationType.purgeTombstone:
              if (op.localDoc != null) {
                purgedTombstoneIds.add(op.localDoc!.id);
              }
              break;

            case SyncOperationType.deleteRemote:
              await _trashRemoteFile(api, op.remoteFile!.id);
              if (op.localDoc != null) {
                purgedTombstoneIds.add(op.localDoc!.id);
              }
              deleted++;
              break;

            case SyncOperationType.uploadNew:
              final local = op.localDoc!;
              final snapshotHash =
                  InkDocument.computeContentHash(local.content);
              final localMd5 = computeMd5Checksum(local.content);
              final fid = await requireFolderId();

              // Ensure we have full folder listing before creating a new file
              // so same-name offline races across Phone + Desktop never duplicate.
              if (!hasFullFolderList) {
                remoteFiles = await _listRemoteFiles(api, fid);
                hasFullFolderList = true;
                freshlyFetchedIds.clear();
              }

              final existingSameName =
                  _matchActiveRemoteByBase(remoteFiles, local.title);
              if (existingSameName != null) {
                if (existingSameName.md5Checksum != null &&
                    existingSameName.md5Checksum!.toLowerCase() == localMd5) {
                  resultDocs.add(local.copyWith(
                    driveFileId: existingSameName.id,
                    lastSyncedAt: existingSameName.modifiedTime,
                    syncedHash: snapshotHash,
                    pendingDriveSync: false,
                  ));
                  break;
                }
                await handleConflictKeepBoth(local, existingSameName);
                break;
              }

              final meta = await _uploadFile(
                api,
                fid,
                local.title,
                local.content,
              );
              final createdTime = meta.modifiedTime ?? DateTime.now().toUtc();
              remoteFiles.add(
                DriveFileMeta(
                  id: meta.id ?? '',
                  name: meta.name ?? '${sanitizeFilename(local.title)}.md',
                  modifiedTime: createdTime,
                  md5Checksum: meta.md5Checksum ?? localMd5,
                ),
              );
              resultDocs.add(local.copyWith(
                driveFileId: meta.id,
                lastSyncedAt: createdTime,
                syncedHash: snapshotHash,
                pendingDriveSync: false,
              ));
              pushed++;
              break;

            case SyncOperationType.uploadUpdate:
              final local = op.localDoc!;
              final snapshotHash =
                  InkDocument.computeContentHash(local.content);
              final localMd5 = computeMd5Checksum(local.content);
              var targetRemote = op.remoteFile!;

              // Pre-upload concurrency guard: verify remote hasn't moved since listing.
              if (!freshlyFetchedIds.contains(targetRemote.id)) {
                final fresh = await _fetchSingleFileMeta(api, targetRemote.id);
                if (fresh == null || fresh.trashed) {
                  final fid = await requireFolderId();
                  final latestList = await _listRemoteFiles(api, fid);
                  final sameName =
                      _matchActiveRemoteByBase(latestList, local.title);
                  if (sameName != null) {
                    if (sameName.md5Checksum != null &&
                        sameName.md5Checksum!.toLowerCase() == localMd5) {
                      resultDocs.add(local.copyWith(
                        driveFileId: sameName.id,
                        lastSyncedAt: sameName.modifiedTime,
                        syncedHash: snapshotHash,
                        pendingDriveSync: false,
                      ));
                    } else {
                      await handleConflictKeepBoth(local, sameName);
                    }
                    break;
                  }
                  final created = await _uploadFile(
                    api,
                    fid,
                    local.title,
                    local.content,
                  );
                  resultDocs.add(local.copyWith(
                    driveFileId: created.id,
                    lastSyncedAt:
                        created.modifiedTime ?? DateTime.now().toUtc(),
                    syncedHash: snapshotHash,
                    pendingDriveSync: false,
                  ));
                  pushed++;
                  break;
                }
                targetRemote = fresh;
                freshlyFetchedIds.add(fresh.id);
              }

              if (targetRemote.md5Checksum != null &&
                  targetRemote.md5Checksum!.toLowerCase() == localMd5) {
                resultDocs.add(local.copyWith(
                  driveFileId: targetRemote.id,
                  lastSyncedAt: targetRemote.modifiedTime,
                  syncedHash: snapshotHash,
                  pendingDriveSync: false,
                ));
                break;
              }

              final lastSynced = local.lastSyncedAt;
              final remoteDiverged = lastSynced != null &&
                  targetRemote.modifiedTime
                      .isAfter(lastSynced.add(const Duration(seconds: 1)));
              if (remoteDiverged) {
                await handleConflictKeepBoth(local, targetRemote);
                break;
              }

              final fid = await requireFolderId();
              final meta = await _uploadFile(
                api,
                fid,
                local.title,
                local.content,
                existingId: targetRemote.id,
                existingName: targetRemote.name,
              );
              resultDocs.add(local.copyWith(
                driveFileId: meta.id,
                lastSyncedAt: meta.modifiedTime ?? DateTime.now().toUtc(),
                syncedHash: snapshotHash,
                pendingDriveSync: false,
              ));
              pushed++;
              break;

            case SyncOperationType.downloadUpdate:
              final local = op.localDoc!;
              final content = await _downloadContent(api, op.remoteFile!.id);
              resultDocs.add(local.copyWith(
                content: content,
                updatedAt: op.remoteFile!.modifiedTime,
                driveFileId: op.remoteFile!.id,
                lastSyncedAt: op.remoteFile!.modifiedTime,
                syncedHash: InkDocument.computeContentHash(content),
                pendingDriveSync: false,
              ));
              pulledDocIds.add(local.id);
              pulled++;
              break;

            case SyncOperationType.downloadNew:
              final remote = op.remoteFile!;
              final content = await _downloadContent(api, remote.id);
              final title = sanitizeFilename(
                remote.name,
                fallback: 'untitled',
                stripAnyMarkdownExtension: true,
              );
              final newDoc = InkDocument(
                id: 'drive-${remote.id}',
                title: title,
                content: content,
                createdAt: remote.modifiedTime,
                updatedAt: remote.modifiedTime,
                driveFileId: remote.id,
                lastSyncedAt: remote.modifiedTime,
                syncedHash: InkDocument.computeContentHash(content),
                pendingDriveSync: false,
              );
              resultDocs.add(newDoc);
              pulledDocIds.add(newDoc.id);
              pulled++;
              break;

            case SyncOperationType.conflictKeepBoth:
              await handleConflictKeepBoth(op.localDoc!, op.remoteFile!);
              break;
          }
        } catch (fileError) {
          // If auth expired (401), bubble up so runTwoWaySyncWithAutoRefresh can retry
          if (fileError is drive.DetailedApiRequestError &&
              fileError.status == 401) {
            rethrow;
          }
          failed++;
          errors.add(fileError.toString().replaceFirst('Bad state: ', ''));
          if (op.localDoc != null) {
            resultDocs.add(op.localDoc!.copyWith(pendingDriveSync: true));
          }
        }
      }

      final syncedAt = DateTime.now().toUtc();
      _lastSyncedAt = syncedAt;
      await _persistCurrentAuth(wasConnected: true);

      final parts = <String>[
        '$pushed pushed',
        '$pulled pulled',
        if (deleted > 0) '$deleted deleted',
        '$conflicts conflicts',
        if (failed > 0) '$failed failed',
      ];
      final summary = 'Synced: ${parts.join(', ')}';
      _lastStatus = summary;
      if (errors.isNotEmpty) {
        _lastError = errors.first;
      }

      return SyncResult(
        documents: resultDocs,
        summary: summary,
        pushed: pushed,
        pulled: pulled,
        deleted: deleted,
        conflicts: conflicts,
        failed: failed,
        syncedAt: syncedAt,
        errors: errors,
        pulledDocIds: pulledDocIds,
        purgedTombstoneIds: purgedTombstoneIds,
        conflictCopies: conflictCopies,
        conflictCopyId: firstConflictCopyId,
        mode: mode,
      );
    } catch (e) {
      _lastError = e.toString().replaceFirst('Bad state: ', '');
      rethrow;
    }
  }

  Future<StoredDriveAuth?> _readAuthSafely() async {
    try {
      return await _tokenStore.read();
    } catch (_) {
      return null;
    }
  }

  Future<void> _persistCurrentAuth({required bool wasConnected}) async {
    try {
      await _tokenStore.write(
        StoredDriveAuth(
          accessToken: _sessionDesktopToken,
          refreshToken: _sessionRefreshToken,
          expiresAt: _sessionExpiresAt,
          email: _cachedEmail,
          wasConnected: wasConnected,
          lastSyncedAt: _lastSyncedAt,
        ),
      );
    } catch (_) {}
  }

  Future<void> _clearAuthSafely() async {
    try {
      await _tokenStore.clear();
    } catch (_) {}
  }
}
