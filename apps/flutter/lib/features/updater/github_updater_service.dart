import 'dart:async';
import 'dart:convert';
import 'dart:io';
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

class GitHubUpdaterService {
  static const _channel = MethodChannel('com.crystal.studio.labs.inkmd/updater');
  static const _lastCheckedKey = 'inkmd_last_update_check_ms';
  static const _skippedTagKey = 'inkmd_skipped_update_tag';
  static const cooldownDuration = Duration(hours: 6);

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
  })  : _client = client ?? http.Client(),
        _platformOverride = platformOverride,
        _abiProvider = abiProvider,
        _downloadDirProvider = downloadDirProvider,
        _canInstallProvider = canInstallProvider,
        _androidInstaller = androidInstaller,
        _desktopInstaller = desktopInstaller;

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
        const [],
        mode: ProcessStartMode.detached,
      );
      return true;
    }

    if (currentPlatform == TargetPlatform.linux) {
      await Process.run('chmod', ['+x', installerFile.path]);
      await Process.start(
        installerFile.path,
        const [],
        mode: ProcessStartMode.detached,
      );
      return true;
    }
    return false;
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

  Future<VerifiedDownloadResult> downloadVerifyAndInstall({
    required GitHubRelease release,
    required ReleaseAsset asset,
    void Function(double progress, int received, int total)? onProgress,
    void Function(String status)? onStageChange,
  }) async {
    if (!isTrustedGitHubUrl(asset.downloadUrl)) {
      throw StateError('Rejected untrusted asset download URL: ${asset.downloadUrl}');
    }

    onStageChange?.call('Fetching SHA256SUMS.txt...');
    final checksumAsset = release.assets.cast<ReleaseAsset?>().firstWhere(
          (a) => a != null && a.name == 'SHA256SUMS.txt',
          orElse: () => null,
        );
    if (checksumAsset == null || !isTrustedGitHubUrl(checksumAsset.downloadUrl)) {
      throw StateError(
        'SHA256SUMS.txt is missing from release ${release.tagName}; update blocked for security.',
      );
    }

    final sumsResp = await _client
        .get(
          Uri.parse(checksumAsset.downloadUrl),
          headers: const {'User-Agent': '${InkAppInfo.appName}/${InkAppInfo.version}'},
        )
        .timeout(const Duration(seconds: 15));
    if (sumsResp.statusCode != 200) {
      throw StateError('Failed to download SHA256SUMS.txt (HTTP ${sumsResp.statusCode}).');
    }

    final checksums = parseSha256Sums(sumsResp.body);
    final expectedSha = checksums[asset.name];
    if (expectedSha == null) {
      throw StateError(
        'No SHA-256 digest entry found for ${asset.name} in SHA256SUMS.txt.',
      );
    }

    onStageChange?.call('Downloading ${asset.name}...');
    final dir = await _resolveTargetDirectory();
    final safeName = sanitizeAssetFilename(asset.name);
    final partFile = File('${dir.path}${Platform.pathSeparator}$safeName.part');
    final finalFile = File('${dir.path}${Platform.pathSeparator}$safeName');
    if (await partFile.exists()) await partFile.delete();

    final request = http.Request('GET', Uri.parse(asset.downloadUrl))
      ..headers['User-Agent'] = '${InkAppInfo.appName}/${InkAppInfo.version}';
    final streamed = await _client.send(request).timeout(const Duration(minutes: 5));

    final effectiveUrl = streamed.request?.url.toString() ?? asset.downloadUrl;
    if (!isTrustedGitHubUrl(effectiveUrl)) {
      throw StateError('Download redirected to untrusted host: $effectiveUrl');
    }
    if (streamed.statusCode != 200) {
      throw StateError('Download failed with HTTP ${streamed.statusCode}');
    }

    final totalBytes = streamed.contentLength ?? asset.sizeBytes;
    var receivedBytes = 0;
    final sink = partFile.openWrite();
    try {
      await for (final chunk in streamed.stream) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        final ratio = totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;
        onProgress?.call(ratio, receivedBytes, totalBytes);
      }
      await sink.flush();
    } catch (e) {
      await sink.close();
      if (await partFile.exists()) await partFile.delete();
      rethrow;
    }
    await sink.close();

    onStageChange?.call('Verifying SHA-256 signature...');
    final digest = await sha256.bind(partFile.openRead()).first;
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
      if (_androidInstaller != null) {
        installLaunched = await _androidInstaller(finalFile.path);
      } else {
        installLaunched = await _channel.invokeMethod<bool>(
              'installApk',
              {'path': finalFile.path},
            ) ??
            false;
      }
    }

    return VerifiedDownloadResult(
      file: finalFile,
      sha256Hex: actualSha,
      androidInstallLaunched: installLaunched,
    );
  }
}
