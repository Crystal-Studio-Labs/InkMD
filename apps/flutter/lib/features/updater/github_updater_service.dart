import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/app_info.dart';

class ReleaseAsset {
  final String name;
  final String downloadUrl;
  final int sizeBytes;

  const ReleaseAsset({
    required this.name,
    required this.downloadUrl,
    required this.sizeBytes,
  });

  factory ReleaseAsset.fromJson(Map<String, dynamic> json) {
    return ReleaseAsset(
      name: (json['name'] as String?) ?? '',
      downloadUrl: (json['browser_download_url'] as String?) ?? '',
      sizeBytes: (json['size'] as int?) ?? 0,
    );
  }
}

class GitHubRelease {
  final String tagName;
  final String title;
  final String body;
  final String htmlUrl;
  final DateTime? publishedAt;
  final bool prerelease;
  final bool draft;
  final List<ReleaseAsset> assets;

  const GitHubRelease({
    required this.tagName,
    required this.title,
    required this.body,
    required this.htmlUrl,
    required this.publishedAt,
    required this.prerelease,
    required this.draft,
    required this.assets,
  });

  String get normalizedVersion => normalizeVersionTag(tagName);

  factory GitHubRelease.fromJson(Map<String, dynamic> json) {
    final rawAssets = (json['assets'] as List<dynamic>?) ?? const [];
    return GitHubRelease(
      tagName: (json['tag_name'] as String?) ?? '',
      title: (json['name'] as String?) ?? '',
      body: (json['body'] as String?) ?? '',
      htmlUrl: (json['html_url'] as String?) ?? InkAppInfo.releasesPageUrl,
      publishedAt: json['published_at'] != null
          ? DateTime.tryParse(json['published_at'] as String)
          : null,
      prerelease: (json['prerelease'] as bool?) ?? false,
      draft: (json['draft'] as bool?) ?? false,
      assets: rawAssets
          .whereType<Map<String, dynamic>>()
          .map(ReleaseAsset.fromJson)
          .toList(),
    );
  }
}

enum UpdateCheckOutcome {
  upToDate,
  updateAvailable,
  skippedByCooldown,
  skippedByUser,
  error,
}

class UpdateCheckResult {
  final UpdateCheckOutcome outcome;
  final GitHubRelease? release;
  final ReleaseAsset? matchedAsset;
  final DateTime? checkedAt;
  final String? errorMessage;

  const UpdateCheckResult({
    required this.outcome,
    this.release,
    this.matchedAsset,
    this.checkedAt,
    this.errorMessage,
  });

  bool get hasUpdate => outcome == UpdateCheckOutcome.updateAvailable && release != null;
}

enum UpdateDownloadStage {
  fetchingChecksums,
  downloading,
  verifyingChecksum,
  verifiedAndReady,
}

class DownloadProgress {
  final double ratio;
  final int receivedBytes;
  final int totalBytes;
  final double bytesPerSecond;
  final int? etaSeconds;

  const DownloadProgress({
    required this.ratio,
    required this.receivedBytes,
    required this.totalBytes,
    this.bytesPerSecond = 0,
    this.etaSeconds,
  });
}

class DownloadCancelledException implements Exception {
  final String message;

  const DownloadCancelledException([this.message = 'Download cancelled by user.']);

  @override
  String toString() => message;
}

class CancelToken {
  bool _isCancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _isCancelled;

  void cancel() {
    if (_isCancelled) return;
    _isCancelled = true;
    final callbacks = List<void Function()>.from(_listeners);
    _listeners.clear();
    for (final callback in callbacks) {
      try {
        callback();
      } catch (_) {
        // Best-effort abort listeners
      }
    }
  }

  void addListener(void Function() listener) {
    if (_isCancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }
}

class VerifiedDownloadResult {
  final File file;
  final String sha256Hex;
  final bool androidInstallLaunched;

  const VerifiedDownloadResult({
    required this.file,
    required this.sha256Hex,
    required this.androidInstallLaunched,
  });
}

String normalizeVersionTag(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '0.0.0';
  return trimmed.replaceFirst(RegExp(r'^[vV]+'), '').split('+').first;
}

/// Compares semantic versions `a` and `b`.
/// Returns `> 0` if `a > b`, `< 0` if `a < b`, `0` if equal.
int compareSemver(String a, String b) {
  final cleanA = normalizeVersionTag(a);
  final cleanB = normalizeVersionTag(b);

  final dashA = cleanA.indexOf('-');
  final dashB = cleanB.indexOf('-');
  final coreA = (dashA >= 0 ? cleanA.substring(0, dashA) : cleanA)
      .split('.')
      .map((s) => int.tryParse(s) ?? 0)
      .toList();
  final coreB = (dashB >= 0 ? cleanB.substring(0, dashB) : cleanB)
      .split('.')
      .map((s) => int.tryParse(s) ?? 0)
      .toList();

  final maxLen = coreA.length > coreB.length ? coreA.length : coreB.length;
  for (var i = 0; i < maxLen; i++) {
    final numA = i < coreA.length ? coreA[i] : 0;
    final numB = i < coreB.length ? coreB[i] : 0;
    if (numA != numB) return numA.compareTo(numB);
  }

  final preA = dashA >= 0 ? cleanA.substring(dashA + 1) : '';
  final preB = dashB >= 0 ? cleanB.substring(dashB + 1) : '';
  if (preA.isEmpty && preB.isEmpty) return 0;
  if (preA.isEmpty) return 1; // Stable > pre-release
  if (preB.isEmpty) return -1;
  return preA.compareTo(preB);
}

bool isTrustedGitHubUrl(String rawUrl) {
  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null || uri.scheme.toLowerCase() != 'https') return false;
  final host = uri.host.toLowerCase();
  return host == 'github.com' ||
      host == 'api.github.com' ||
      host.endsWith('.githubusercontent.com');
}

String sanitizeAssetFilename(String name) {
  final base = name.split(RegExp(r'[\\/]')).last.trim();
  final clean = base.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  if (clean.isEmpty || clean == '.' || clean == '..') {
    return 'inkmd-update.bin';
  }
  return clean;
}

Map<String, String> parseSha256Sums(String body) {
  final result = <String, String>{};
  final linePattern = RegExp(r'^([a-fA-F0-9]{64})\s+\*?(.+)$');
  for (final rawLine in body.split(RegExp(r'\r?\n'))) {
    final trimmed = rawLine.trim();
    if (trimmed.isEmpty) continue;
    final match = linePattern.firstMatch(trimmed);
    if (match == null) continue;
    final hex = match.group(1)!.toLowerCase();
    final fileName = match.group(2)!.split(RegExp(r'[\\/]')).last.trim();
    if (fileName.isNotEmpty) {
      result[fileName] = hex;
    }
  }
  return result;
}

ReleaseAsset? selectPlatformAsset(
  List<ReleaseAsset> assets,
  TargetPlatform platform, {
  String? androidAbi,
}) {
  final valid = assets.where((a) => isTrustedGitHubUrl(a.downloadUrl)).toList();
  if (valid.isEmpty) return null;

  if (platform == TargetPlatform.android) {
    if (androidAbi != null && androidAbi.isNotEmpty) {
      for (final asset in valid) {
        if (asset.name.contains('Android-$androidAbi') && asset.name.endsWith('.apk')) {
          return asset;
        }
      }
    }
    for (final asset in valid) {
      if (asset.name.contains('Android-Universal') && asset.name.endsWith('.apk')) {
        return asset;
      }
    }
    for (final asset in valid) {
      if (asset.name.endsWith('.apk')) return asset;
    }
    return null;
  }

  if (platform == TargetPlatform.windows) {
    for (final asset in valid) {
      if (asset.name.contains('Windows') && asset.name.endsWith('-Setup.exe')) return asset;
    }
    for (final asset in valid) {
      if (asset.name.contains('Windows') && asset.name.endsWith('.zip')) return asset;
    }
    return null;
  }

  if (platform == TargetPlatform.linux) {
    for (final asset in valid) {
      if (asset.name.contains('Linux') && asset.name.endsWith('-Setup.run')) return asset;
    }
    for (final asset in valid) {
      if (asset.name.contains('Linux') && asset.name.endsWith('.AppImage')) return asset;
    }
    for (final asset in valid) {
      if (asset.name.contains('Linux') && asset.name.endsWith('.tar.gz')) return asset;
    }
    return null;
  }

  return null;
}

String formatBytes(int bytes) {
  if (bytes <= 0) return 'Unknown size';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String formatTransferSpeedMb(double bytesPerSecond) {
  if (bytesPerSecond <= 0) return '0.00 MB/s';
  final mbPerSec = bytesPerSecond / (1024 * 1024);
  return '${mbPerSec.toStringAsFixed(2)} MB/s';
}

String formatEtaSeconds(int? etaSeconds) {
  if (etaSeconds == null || etaSeconds < 0) return '--';
  if (etaSeconds < 60) return '${etaSeconds}s';
  final minutes = etaSeconds ~/ 60;
  final seconds = etaSeconds % 60;
  if (minutes < 60) return '${minutes}m ${seconds}s';
  final hours = minutes ~/ 60;
  final remMinutes = minutes % 60;
  return '${hours}h ${remMinutes}m';
}

class GitHubUpdaterService {
  static const _channel = MethodChannel('com.crystal.studio.labs.inkmd/updater');
  static const _lastCheckedKey = 'inkmd_last_update_check_ms';
  static const _skippedTagKey = 'inkmd_skipped_update_tag';
  static const cooldownDuration = Duration(hours: 6);
  static const int writeBufferThresholdBytes = 256 * 1024;
  static const Duration progressThrottleInterval = Duration(milliseconds: 100);
  static const Duration httpConnectionTimeout = Duration(seconds: 20);
  static const int _maxRedirects = 8;

  final http.Client? _injectedClient;
  final http.Client _client;
  final TargetPlatform? _platformOverride;
  final Future<String?> Function()? _abiProvider;
  final Future<Directory?> Function()? _downloadDirProvider;
  final Future<bool> Function()? _canInstallProvider;
  final Future<bool> Function(String apkPath)? _androidInstaller;
  final Future<bool> Function(String installerPath)? _desktopInstaller;

  GitHubUpdaterService({
    http.Client? client,
    TargetPlatform? platformOverride,
    Future<String?> Function()? abiProvider,
    Future<Directory?> Function()? downloadDirProvider,
    Future<bool> Function()? canInstallProvider,
    Future<bool> Function(String apkPath)? androidInstaller,
    Future<bool> Function(String installerPath)? desktopInstaller,
  })  : _injectedClient = client,
        _client = client ?? http.Client(),
        _platformOverride = platformOverride,
        _abiProvider = abiProvider,
        _downloadDirProvider = downloadDirProvider,
        _canInstallProvider = canInstallProvider,
        _androidInstaller = androidInstaller,
        _desktopInstaller = desktopInstaller;

  @visibleForTesting
  static HttpClient createTunedHttpClient() {
    return HttpClient()
      ..autoUncompress = false
      ..connectionTimeout = httpConnectionTimeout;
  }

  bool isRunnableDesktopInstaller(File file) {
    final lower = file.path.toLowerCase();
    if (currentPlatform == TargetPlatform.windows) {
      return lower.endsWith('.exe');
    }
    if (currentPlatform == TargetPlatform.linux) {
      return lower.endsWith('.run') || lower.endsWith('.appimage');
    }
    return false;
  }

  Future<bool> launchDesktopInstaller(File installerFile) async {
    if (!installerFile.existsSync()) {
      throw StateError('Installer file not found: ${installerFile.path}');
    }
    if (!isRunnableDesktopInstaller(installerFile)) {
      return false;
    }
    if (_desktopInstaller != null) {
      return _desktopInstaller(installerFile.path);
    }

    if (currentPlatform == TargetPlatform.windows) {
      await Process.start(
        installerFile.path,
        const ['/CLOSEAPPLICATIONS', '/RESTARTAPPLICATIONS'],
        mode: ProcessStartMode.detached,
      );
      return true;
    }

    if (currentPlatform == TargetPlatform.linux) {
      await Process.run('chmod', ['+x', installerFile.path]);
      final args = <String>[];
      if (installerFile.path.toLowerCase().endsWith('.run')) {
        final exe = Platform.resolvedExecutable;
        final modeFlag = exe.startsWith('/opt/inkmd/') ? '--system' : '--user';
        args.addAll([
          '--yes',
          modeFlag,
          '--relaunch',
          '--cleanup-file',
          installerFile.path,
        ]);
      }
      await Process.start(
        installerFile.path,
        args,
        mode: ProcessStartMode.detached,
      );
      return true;
    }
    return false;
  }

  Future<bool> launchAndroidInstaller(File apkFile) async {
    if (!apkFile.existsSync()) {
      throw StateError('APK file not found: ${apkFile.path}');
    }
    if (_androidInstaller != null) {
      return _androidInstaller(apkFile.path);
    }
    if (kIsWeb || currentPlatform != TargetPlatform.android) {
      return false;
    }
    return await _channel.invokeMethod<bool>(
          'installApk',
          {'path': apkFile.path},
        ) ??
        false;
  }

  TargetPlatform get currentPlatform => _platformOverride ?? defaultTargetPlatform;

  Future<String?> getAndroidAbi() async {
    if (_abiProvider != null) return _abiProvider();
    if (kIsWeb || currentPlatform != TargetPlatform.android) return null;
    try {
      return await _channel.invokeMethod<String>('getDeviceAbi');
    } catch (_) {
      return null;
    }
  }

  Future<bool> canRequestPackageInstalls() async {
    if (_canInstallProvider != null) return _canInstallProvider();
    if (kIsWeb || currentPlatform != TargetPlatform.android) return true;
    try {
      return await _channel.invokeMethod<bool>('canRequestPackageInstalls') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> openUnknownAppSourcesSettings() async {
    if (kIsWeb || currentPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('openUnknownAppSourcesSettings');
    } catch (_) {
      // Ignore if activity unavailable
    }
  }

  Future<void> skipVersion(String tagName) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_skippedTagKey, normalizeVersionTag(tagName));
  }

  Future<void> clearSkippedVersion() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_skippedTagKey);
  }

  Future<DateTime?> getLastCheckedTime() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_lastCheckedKey);
    return ms != null ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
  }

  Future<UpdateCheckResult> checkForUpdates({
    bool force = false,
    String currentVersion = InkAppInfo.version,
  }) async {
    if (kIsWeb) {
      return const UpdateCheckResult(outcome: UpdateCheckOutcome.upToDate);
    }

    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final lastMs = prefs.getInt(_lastCheckedKey);
    if (!force && lastMs != null) {
      final lastChecked = DateTime.fromMillisecondsSinceEpoch(lastMs);
      if (now.difference(lastChecked) < cooldownDuration) {
        return UpdateCheckResult(
          outcome: UpdateCheckOutcome.skippedByCooldown,
          checkedAt: lastChecked,
        );
      }
    }

    try {
      final response = await _client
          .get(
            Uri.parse(InkAppInfo.latestReleaseApiUrl),
            headers: const {
              'Accept': 'application/vnd.github+json',
              'User-Agent': '${InkAppInfo.appName}/${InkAppInfo.version}',
            },
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode != 200) {
        return UpdateCheckResult(
          outcome: UpdateCheckOutcome.error,
          errorMessage: 'GitHub Releases returned HTTP ${response.statusCode}',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return const UpdateCheckResult(
          outcome: UpdateCheckOutcome.error,
          errorMessage: 'Unexpected response format from GitHub Releases API',
        );
      }

      final release = GitHubRelease.fromJson(decoded);
      if (!isTrustedGitHubUrl(release.htmlUrl)) {
        return const UpdateCheckResult(
          outcome: UpdateCheckOutcome.error,
          errorMessage: 'Untrusted release URL rejected',
        );
      }

      await prefs.setInt(_lastCheckedKey, now.millisecondsSinceEpoch);

      // Stable releases only
      if (release.draft || release.prerelease || release.tagName.trim().isEmpty) {
        return UpdateCheckResult(outcome: UpdateCheckOutcome.upToDate, checkedAt: now);
      }

      if (compareSemver(release.tagName, currentVersion) <= 0) {
        return UpdateCheckResult(
          outcome: UpdateCheckOutcome.upToDate,
          release: release,
          checkedAt: now,
        );
      }

      final skipped = prefs.getString(_skippedTagKey);
      if (!force && skipped != null && skipped == release.normalizedVersion) {
        return UpdateCheckResult(
          outcome: UpdateCheckOutcome.skippedByUser,
          release: release,
          checkedAt: now,
        );
      }

      final abi = await getAndroidAbi();
      final asset = selectPlatformAsset(release.assets, currentPlatform, androidAbi: abi);
      return UpdateCheckResult(
        outcome: UpdateCheckOutcome.updateAvailable,
        release: release,
        matchedAsset: asset,
        checkedAt: now,
      );
    } catch (e) {
      return UpdateCheckResult(
        outcome: UpdateCheckOutcome.error,
        errorMessage: 'Unable to check for updates: $e',
      );
    }
  }

  Future<Directory> _resolveTargetDirectory() async {
    if (_downloadDirProvider != null) {
      final provided = await _downloadDirProvider();
      if (provided != null) {
        if (!await provided.exists()) await provided.create(recursive: true);
        return provided;
      }
    }

    if (currentPlatform == TargetPlatform.android) {
      final cache = await getTemporaryDirectory();
      final updatesDir = Directory('${cache.path}${Platform.pathSeparator}inkmd_updates');
      if (!await updatesDir.exists()) await updatesDir.create(recursive: true);
      return updatesDir;
    }

    Directory? baseDir;
    try {
      baseDir = await getDownloadsDirectory();
    } catch (_) {
      baseDir = null;
    }
    baseDir ??= await getApplicationDocumentsDirectory();
    final updatesDir = Directory('${baseDir.path}${Platform.pathSeparator}InkMD-Updates');
    if (!await updatesDir.exists()) await updatesDir.create(recursive: true);
    return updatesDir;
  }

  static bool _isRedirectStatus(int statusCode) {
    return statusCode == HttpStatus.movedPermanently ||
        statusCode == HttpStatus.found ||
        statusCode == HttpStatus.seeOther ||
        statusCode == HttpStatus.temporaryRedirect ||
        statusCode == HttpStatus.permanentRedirect;
  }

  Future<HttpClientResponse> _openTrustedGet(
    HttpClient httpClient,
    Uri initialUri, {
    required Duration responseTimeout,
    CancelToken? cancelToken,
  }) async {
    var currentUri = initialUri;
    for (var hop = 0; hop <= _maxRedirects; hop++) {
      if (cancelToken?.isCancelled ?? false) {
        throw const DownloadCancelledException();
      }
      if (!isTrustedGitHubUrl(currentUri.toString())) {
        throw StateError('Download redirected to untrusted host: $currentUri');
      }

      final request = await httpClient.getUrl(currentUri).timeout(httpConnectionTimeout);
      request.followRedirects = false;
      request.headers.set(
        HttpHeaders.userAgentHeader,
        '${InkAppInfo.appName}/${InkAppInfo.version}',
      );

      final response = await request.close().timeout(responseTimeout);
      if (_isRedirectStatus(response.statusCode)) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.drain<void>();
        if (location == null || location.trim().isEmpty) {
          throw StateError('Redirect response from $currentUri missing Location header');
        }
        final nextUri = currentUri.resolve(location.trim());
        if (!isTrustedGitHubUrl(nextUri.toString())) {
          throw StateError('Download redirected to untrusted host: $nextUri');
        }
        currentUri = nextUri;
        continue;
      }

      return response;
    }

    throw StateError('Exceeded maximum redirects ($_maxRedirects) while downloading from GitHub');
  }

  Future<String> _fetchChecksumManifest({
    required ReleaseAsset checksumAsset,
    HttpClient? ioClient,
    CancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled ?? false) {
      throw const DownloadCancelledException();
    }

    final injected = _injectedClient;
    if (injected != null) {
      final sumsResp = await injected
          .get(
            Uri.parse(checksumAsset.downloadUrl),
            headers: const {'User-Agent': '${InkAppInfo.appName}/${InkAppInfo.version}'},
          )
          .timeout(const Duration(seconds: 15));
      if (cancelToken?.isCancelled ?? false) {
        throw const DownloadCancelledException();
      }
      if (sumsResp.statusCode != 200) {
        throw StateError('Failed to download SHA256SUMS.txt (HTTP ${sumsResp.statusCode}).');
      }
      return sumsResp.body;
    }

    final response = await _openTrustedGet(
      ioClient!,
      Uri.parse(checksumAsset.downloadUrl),
      responseTimeout: const Duration(seconds: 20),
      cancelToken: cancelToken,
    );
    if (response.statusCode != 200) {
      await response.drain<void>();
      throw StateError('Failed to download SHA256SUMS.txt (HTTP ${response.statusCode}).');
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (cancelToken?.isCancelled ?? false) {
        throw const DownloadCancelledException();
      }
      builder.add(chunk);
    }
    return utf8.decode(builder.takeBytes());
  }

  Future<void> _streamToPartFile({
    required Stream<List<int>> stream,
    required File partFile,
    required int totalBytes,
    CancelToken? cancelToken,
    void Function(DownloadProgress progress)? onProgress,
  }) async {
    final raf = await partFile.open(mode: FileMode.write);
    final buffer = BytesBuilder(copy: false);
    final stopwatch = Stopwatch()..start();
    final completer = Completer<void>();

    var receivedBytes = 0;
    var lastEmitMs = -progressThrottleInterval.inMilliseconds;
    var lastRateSampleMs = 0;
    var lastRateBytes = 0;
    var smoothedBps = 0.0;
    var deletePartOnExit = true;
    Future<void> pendingWrite = Future<void>.value();
    late final StreamSubscription<List<int>> subscription;

    void emitProgress({bool force = false}) {
      if (onProgress == null) return;
      final elapsedMs = stopwatch.elapsedMilliseconds;
      if (!force && (elapsedMs - lastEmitMs) < progressThrottleInterval.inMilliseconds) {
        return;
      }
      lastEmitMs = elapsedMs;

      final deltaMs = elapsedMs - lastRateSampleMs;
      if (deltaMs >= progressThrottleInterval.inMilliseconds && receivedBytes > lastRateBytes) {
        final instantBps = (receivedBytes - lastRateBytes) / (deltaMs / 1000.0);
        smoothedBps = smoothedBps <= 0 ? instantBps : (smoothedBps * 0.65) + (instantBps * 0.35);
        lastRateSampleMs = elapsedMs;
        lastRateBytes = receivedBytes;
      } else if (smoothedBps <= 0) {
        final elapsedSec = stopwatch.elapsedMicroseconds / 1000000.0;
        if (elapsedSec >= 0.001) {
          smoothedBps = receivedBytes / elapsedSec;
        }
      }

      final ratio = totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;
      int? etaSeconds;
      if (totalBytes > 0 && smoothedBps > 0) {
        final remaining = (totalBytes - receivedBytes).clamp(0, totalBytes);
        etaSeconds = remaining == 0 ? 0 : (remaining / smoothedBps).ceil();
      }

      onProgress(
        DownloadProgress(
          ratio: ratio,
          receivedBytes: receivedBytes,
          totalBytes: totalBytes,
          bytesPerSecond: smoothedBps,
          etaSeconds: etaSeconds,
        ),
      );
    }

    void abortForCancel() {
      if (!completer.isCompleted) {
        unawaited(subscription.cancel());
        completer.completeError(const DownloadCancelledException());
      }
    }

    cancelToken?.addListener(abortForCancel);

    subscription = stream.listen(
      (chunk) {
        if (cancelToken?.isCancelled ?? false) {
          abortForCancel();
          return;
        }
        buffer.add(chunk);
        receivedBytes += chunk.length;
        emitProgress();

        if (buffer.length >= writeBufferThresholdBytes) {
          subscription.pause();
          final bytesToWrite = buffer.takeBytes();
          pendingWrite = pendingWrite.then((_) => raf.writeFrom(bytesToWrite));
          pendingWrite.then(
            (_) {
              if (cancelToken?.isCancelled ?? false) {
                abortForCancel();
              } else if (!completer.isCompleted) {
                subscription.resume();
              }
            },
            onError: (Object err, StackTrace st) {
              if (!completer.isCompleted) {
                unawaited(subscription.cancel());
                completer.completeError(err, st);
              }
            },
          );
        }
      },
      onDone: () async {
        if (completer.isCompleted) return;
        try {
          await pendingWrite;
          if (cancelToken?.isCancelled ?? false) {
            completer.completeError(const DownloadCancelledException());
            return;
          }
          if (buffer.isNotEmpty) {
            await raf.writeFrom(buffer.takeBytes());
          }
          await raf.flush();
          emitProgress(force: true);
          deletePartOnExit = false;
          completer.complete();
        } catch (err, st) {
          if (!completer.isCompleted) {
            completer.completeError(err, st);
          }
        }
      },
      onError: (Object err, StackTrace st) {
        if (!completer.isCompleted) {
          if (cancelToken?.isCancelled ?? false) {
            completer.completeError(const DownloadCancelledException());
          } else {
            completer.completeError(err, st);
          }
        }
      },
      cancelOnError: true,
    );

    try {
      await completer.future;
    } finally {
      cancelToken?.removeListener(abortForCancel);
      await subscription.cancel();
      try {
        await pendingWrite;
      } catch (_) {
        // Pending write failure already propagated or superseded by cancellation
      }
      buffer.clear();
      await raf.close();
      if (deletePartOnExit && await partFile.exists()) {
        await partFile.delete();
      }
    }
  }

  Future<VerifiedDownloadResult> downloadVerifyAndInstall({
    required GitHubRelease release,
    required ReleaseAsset asset,
    void Function(DownloadProgress progress)? onProgress,
    void Function(String status)? onStageChange,
    void Function(UpdateDownloadStage stage)? onStage,
    CancelToken? cancelToken,
  }) async {
    if (!isTrustedGitHubUrl(asset.downloadUrl)) {
      throw StateError('Rejected untrusted asset download URL: ${asset.downloadUrl}');
    }
    if (cancelToken?.isCancelled ?? false) {
      throw const DownloadCancelledException();
    }

    final checksumAsset = release.assets.cast<ReleaseAsset?>().firstWhere(
          (a) => a != null && a.name == 'SHA256SUMS.txt',
          orElse: () => null,
        );
    if (checksumAsset == null || !isTrustedGitHubUrl(checksumAsset.downloadUrl)) {
      throw StateError(
        'SHA256SUMS.txt is missing from release ${release.tagName}; update blocked for security.',
      );
    }

    final ioClient = _injectedClient == null ? createTunedHttpClient() : null;
    void closeIoOnCancel() => ioClient?.close(force: true);
    if (ioClient != null) {
      cancelToken?.addListener(closeIoOnCancel);
    }

    File? partFile;
    try {
      onStage?.call(UpdateDownloadStage.fetchingChecksums);
      onStageChange?.call('Fetching SHA256SUMS.txt...');

      final sumsBody = await _fetchChecksumManifest(
        checksumAsset: checksumAsset,
        ioClient: ioClient,
        cancelToken: cancelToken,
      );

      final checksums = parseSha256Sums(sumsBody);
      final expectedSha = checksums[asset.name];
      if (expectedSha == null) {
        throw StateError(
          'No SHA-256 digest entry found for ${asset.name} in SHA256SUMS.txt.',
        );
      }

      if (cancelToken?.isCancelled ?? false) {
        throw const DownloadCancelledException();
      }

      onStage?.call(UpdateDownloadStage.downloading);
      onStageChange?.call('Downloading ${asset.name}...');

      final dir = await _resolveTargetDirectory();
      final safeName = sanitizeAssetFilename(asset.name);
      partFile = File('${dir.path}${Platform.pathSeparator}$safeName.part');
      final finalFile = File('${dir.path}${Platform.pathSeparator}$safeName');
      if (await partFile.exists()) await partFile.delete();

      final injected = _injectedClient;
      if (injected != null) {
        final request = http.Request('GET', Uri.parse(asset.downloadUrl))
          ..headers['User-Agent'] = '${InkAppInfo.appName}/${InkAppInfo.version}';
        final streamed = await injected.send(request).timeout(const Duration(minutes: 5));

        final effectiveUrl = streamed.request?.url.toString() ?? asset.downloadUrl;
        if (!isTrustedGitHubUrl(effectiveUrl)) {
          throw StateError('Download redirected to untrusted host: $effectiveUrl');
        }
        if (streamed.statusCode != 200) {
          throw StateError('Download failed with HTTP ${streamed.statusCode}');
        }

        final headerLen = (streamed.contentLength ?? 0) > 0 ? streamed.contentLength! : 0;
        final totalBytes = headerLen > 0 ? headerLen : asset.sizeBytes;
        await _streamToPartFile(
          stream: streamed.stream,
          partFile: partFile,
          totalBytes: totalBytes,
          cancelToken: cancelToken,
          onProgress: onProgress,
        );
      } else {
        final response = await _openTrustedGet(
          ioClient!,
          Uri.parse(asset.downloadUrl),
          responseTimeout: const Duration(minutes: 10),
          cancelToken: cancelToken,
        );
        if (response.statusCode != 200) {
          await response.drain<void>();
          throw StateError('Download failed with HTTP ${response.statusCode}');
        }

        final headerLen = response.contentLength > 0 ? response.contentLength : 0;
        final totalBytes = headerLen > 0 ? headerLen : asset.sizeBytes;
        await _streamToPartFile(
          stream: response,
          partFile: partFile,
          totalBytes: totalBytes,
          cancelToken: cancelToken,
          onProgress: onProgress,
        );
      }

      if (cancelToken?.isCancelled ?? false) {
        if (await partFile.exists()) await partFile.delete();
        throw const DownloadCancelledException();
      }

      onStage?.call(UpdateDownloadStage.verifyingChecksum);
      onStageChange?.call('Verifying SHA-256 signature...');

      final digest = await sha256.bind(partFile.openRead()).first;
      if (cancelToken?.isCancelled ?? false) {
        if (await partFile.exists()) await partFile.delete();
        throw const DownloadCancelledException();
      }

      final actualSha = digest.toString().toLowerCase();
      if (actualSha != expectedSha) {
        if (await partFile.exists()) await partFile.delete();
        throw StateError(
          'SHA-256 verification failed for $safeName (expected $expectedSha, got $actualSha). Deleted corrupted file.',
        );
      }

      if (await finalFile.exists()) await finalFile.delete();
      await partFile.rename(finalFile.path);

      var installLaunched = false;
      if (currentPlatform == TargetPlatform.android) {
        onStageChange?.call('Launching Android package installer...');
        installLaunched = await launchAndroidInstaller(finalFile);
      }

      onStage?.call(UpdateDownloadStage.verifiedAndReady);
      return VerifiedDownloadResult(
        file: finalFile,
        sha256Hex: actualSha,
        androidInstallLaunched: installLaunched,
      );
    } catch (e) {
      if (partFile != null && await partFile.exists()) {
        try {
          await partFile.delete();
        } catch (_) {
          // Best-effort cleanup
        }
      }
      if (cancelToken?.isCancelled ?? false) {
        if (e is DownloadCancelledException) rethrow;
        throw const DownloadCancelledException();
      }
      rethrow;
    } finally {
      if (ioClient != null) {
        cancelToken?.removeListener(closeIoOnCancel);
        ioClient.close(force: cancelToken?.isCancelled ?? false);
      }
    }
  }
}
