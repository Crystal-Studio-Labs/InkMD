import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/app_info.dart';
import 'update_manifest.dart';

export 'update_manifest.dart';

/// Primary CDN manifest URL (ETag + 304, avoids GitHub REST API rate limits).
const String kPrimaryUpdateManifestUrl =
    'https://ink-md.vercel.app/updates/latest.json';

/// Secondary CDN fallback manifest URL hosted directly on GitHub Releases.
const String kFallbackUpdateManifestUrl =
    'https://github.com/Crystal-Studio-Labs/InkMD/releases/latest/download/update.json';

/// Detected Linux installation strategy used to avoid corrupting dpkg installs
/// or leaving stale AppImages behind.
enum LinuxInstallType {
  appImage,
  deb,
  userTar,
  systemRun,
  unknown,
}

class ReleaseAsset {
  final String name;
  final String downloadUrl;
  final int sizeBytes;
  final String? sha256;

  const ReleaseAsset({
    required this.name,
    required this.downloadUrl,
    required this.sizeBytes,
    this.sha256,
  });

  factory ReleaseAsset.fromManifest(ManifestAsset asset) {
    return ReleaseAsset(
      name: asset.name,
      downloadUrl: asset.url,
      sizeBytes: asset.sizeBytes,
      sha256: asset.sha256,
    );
  }

  factory ReleaseAsset.fromJson(Map<String, dynamic> json) {
    final rawSize = json['size'] ?? json['sizeBytes'];
    final size =
        rawSize is int ? rawSize : (rawSize is num ? rawSize.toInt() : 0);
    return ReleaseAsset(
      name: (json['name'] as String?) ?? '',
      downloadUrl: (json['browser_download_url'] as String?) ??
          (json['url'] as String?) ??
          '',
      sizeBytes: size,
      sha256: json['sha256'] as String?,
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
  final bool signatureVerified;
  final String? minSupportedVersion;

  const GitHubRelease({
    required this.tagName,
    required this.title,
    required this.body,
    required this.htmlUrl,
    required this.publishedAt,
    required this.prerelease,
    required this.draft,
    required this.assets,
    this.signatureVerified = false,
    this.minSupportedVersion,
  });

  String get normalizedVersion => normalizeVersionTag(tagName);

  factory GitHubRelease.fromManifest(UpdateManifest manifest) {
    return GitHubRelease(
      tagName: 'v${manifest.normalizedVersion}',
      title: '${InkAppInfo.appName} v${manifest.normalizedVersion}',
      body: manifest.notes,
      htmlUrl: manifest.notesUrl ?? InkAppInfo.releasesPageUrl,
      publishedAt: manifest.publishedAt,
      prerelease: manifest.channel.toLowerCase() != 'stable',
      draft: false,
      assets: manifest.assets.values.map(ReleaseAsset.fromManifest).toList(),
      signatureVerified: manifest.signatureVerified,
      minSupportedVersion: manifest.minSupportedVersion,
    );
  }

  factory GitHubRelease.fromJson(Map<String, dynamic> json) {
    final rawAssets = (json['assets'] as List<dynamic>?) ?? const <dynamic>[];
    return GitHubRelease(
      tagName: (json['tag_name'] as String?) ?? '',
      title: (json['name'] as String?) ?? '',
      body: (json['body'] as String?) ?? '',
      htmlUrl: (json['html_url'] as String?) ?? InkAppInfo.releasesPageUrl,
      publishedAt: json['published_at'] is String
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
  notModified,
  skippedByCooldown,
  managedExternally,
  error,
}

class UpdateCheckResult {
  final UpdateCheckOutcome outcome;
  final GitHubRelease? release;
  final UpdateManifest? manifest;
  final ReleaseAsset? matchedAsset;
  final DateTime? checkedAt;
  final String? errorMessage;
  final LinuxInstallType? linuxInstallType;
  final String? distributionFlavor;
  final bool signatureVerified;

  const UpdateCheckResult({
    required this.outcome,
    this.release,
    this.manifest,
    this.matchedAsset,
    this.checkedAt,
    this.errorMessage,
    this.linuxInstallType,
    this.distributionFlavor,
    this.signatureVerified = false,
  });

  bool get hasUpdate =>
      outcome == UpdateCheckOutcome.updateAvailable && release != null;
}

enum UpdateDownloadStage {
  fetchingManifest,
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

  const DownloadCancelledException([
    this.message = 'Download cancelled.',
  ]);

  @override
  String toString() => message;
}

class CancelToken {
  bool _isCancelled = false;
  final List<void Function()> _listeners = <void Function()>[];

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
  final int sizeBytes;
  final bool androidInstallLaunched;
  final bool signatureVerified;

  const VerifiedDownloadResult({
    required this.file,
    required this.sha256Hex,
    required this.sizeBytes,
    required this.androidInstallLaunched,
    this.signatureVerified = false,
  });
}

/// Strictly validates update download URLs against [kTrustedUpdateHosts],
/// HTTPS scheme, empty userinfo, and port 443.
bool isTrustedGitHubUrl(String rawUrl) => isTrustedUpdateUrl(rawUrl);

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
  LinuxInstallType linuxInstallType = LinuxInstallType.unknown,
}) {
  final valid = assets.where((a) => isTrustedUpdateUrl(a.downloadUrl)).toList();
  if (valid.isEmpty) return null;

  if (platform == TargetPlatform.android) {
    if (androidAbi != null && androidAbi.isNotEmpty) {
      for (final asset in valid) {
        if (asset.name.contains('Android-$androidAbi') &&
            asset.name.endsWith('.apk')) {
          return asset;
        }
      }
    }
    for (final asset in valid) {
      if (asset.name.contains('Android-Universal') &&
          asset.name.endsWith('.apk')) {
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
      if (asset.name.contains('Windows') && asset.name.endsWith('-Setup.exe')) {
        return asset;
      }
    }
    return null;
  }

  if (platform == TargetPlatform.linux) {
    if (linuxInstallType == LinuxInstallType.deb) {
      return null; // Managed by apt/dpkg
    }
    if (linuxInstallType == LinuxInstallType.appImage) {
      for (final asset in valid) {
        if (asset.name.contains('Linux') && asset.name.endsWith('.AppImage')) {
          return asset;
        }
      }
    }
    if (linuxInstallType == LinuxInstallType.userTar) {
      for (final asset in valid) {
        if (asset.name.contains('Linux') && asset.name.endsWith('.tar.gz')) {
          return asset;
        }
      }
    }
    for (final asset in valid) {
      if (asset.name.contains('Linux') && asset.name.endsWith('-Setup.run')) {
        return asset;
      }
    }
    for (final asset in valid) {
      if (asset.name.contains('Linux') && asset.name.endsWith('.AppImage')) {
        return asset;
      }
    }
    for (final asset in valid) {
      if (asset.name.contains('Linux') && asset.name.endsWith('.tar.gz')) {
        return asset;
      }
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

/// Core signed manifest fetcher, verifier, app-private stager, and platform
/// installer runner for InkMD.
class GitHubUpdaterService {
  static const MethodChannel _channel =
      MethodChannel('com.crystal.studio.labs.inkmd/updater');
  static const String _lastCheckedKey = 'inkmd_last_update_check_ms';
  static const String _manifestEtagKey = 'inkmd_update_manifest_etag';
  static const String _windowsAppIdKey =
      r'{B7F4E2A1-8C3D-4E5F-9A1B-2C3D4E5F6A7B}_is1';

  static const Duration cooldownDuration = Duration(hours: 6);
  static const int writeBufferThresholdBytes = 256 * 1024;
  static const Duration progressThrottleInterval = Duration(milliseconds: 100);
  static const Duration httpConnectionTimeout = Duration(seconds: 20);
  static const int _maxRedirects = 8;

  final http.Client? _injectedClient;
  final TargetPlatform? _platformOverride;
  final String _publicKeyBase64;
  final String _primaryManifestUrl;
  final String _fallbackManifestUrl;
  final Future<String?> Function()? _abiProvider;
  final Future<String> Function()? _flavorProvider;
  final Future<String> Function()? _versionProvider;
  final Future<Directory?> Function()? _downloadDirProvider;
  final Future<bool> Function()? _canInstallProvider;
  final Future<bool> Function(String apkPath)? _androidInstaller;
  final Future<bool> Function(String installerPath)? _desktopInstaller;
  final Future<LinuxInstallType> Function()? _linuxInstallTypeProvider;
  final void Function(String status, String? message)? _installStatusListener;

  GitHubUpdaterService({
    http.Client? client,
    TargetPlatform? platformOverride,
    String publicKeyBase64 = kUpdateSigningPublicKeyBase64,
    String primaryManifestUrl = kPrimaryUpdateManifestUrl,
    String fallbackManifestUrl = kFallbackUpdateManifestUrl,
    Future<String?> Function()? abiProvider,
    Future<String> Function()? flavorProvider,
    Future<String> Function()? versionProvider,
    Future<Directory?> Function()? downloadDirProvider,
    Future<bool> Function()? canInstallProvider,
    Future<bool> Function(String apkPath)? androidInstaller,
    Future<bool> Function(String installerPath)? desktopInstaller,
    Future<LinuxInstallType> Function()? linuxInstallTypeProvider,
    void Function(String status, String? message)? installStatusListener,
  })  : _injectedClient = client,
        _platformOverride = platformOverride,
        _publicKeyBase64 = publicKeyBase64,
        _primaryManifestUrl = primaryManifestUrl,
        _fallbackManifestUrl = fallbackManifestUrl,
        _abiProvider = abiProvider,
        _flavorProvider = flavorProvider,
        _versionProvider = versionProvider,
        _downloadDirProvider = downloadDirProvider,
        _canInstallProvider = canInstallProvider,
        _androidInstaller = androidInstaller,
        _desktopInstaller = desktopInstaller,
        _linuxInstallTypeProvider = linuxInstallTypeProvider,
        _installStatusListener = installStatusListener {
    if (!kIsWeb && currentPlatform == TargetPlatform.android) {
      _channel.setMethodCallHandler((MethodCall call) async {
        if (call.method == 'onInstallStatus') {
          final args = call.arguments;
          if (args is Map) {
            final status = args['status']?.toString() ?? 'unknown';
            final message = args['message']?.toString();
            _installStatusListener?.call(status, message);
          }
        }
      });
    }
  }

  @visibleForTesting
  static HttpClient createTunedHttpClient() {
    return HttpClient()
      ..autoUncompress = false
      ..connectionTimeout = httpConnectionTimeout;
  }

  TargetPlatform get currentPlatform =>
      _platformOverride ?? defaultTargetPlatform;

  Future<String> getCurrentVersion() async {
    if (_versionProvider != null) {
      return normalizeVersionTag(await _versionProvider());
    }
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.trim().isNotEmpty) {
        return normalizeVersionTag(info.version);
      }
    } catch (_) {
      // Fallback when platform plugin isn't registered (e.g. headless unit test).
    }
    return normalizeVersionTag(InkAppInfo.version);
  }

  Future<String> getDistributionFlavor() async {
    if (_flavorProvider != null) return _flavorProvider();
    if (kIsWeb || currentPlatform != TargetPlatform.android) {
      return 'direct';
    }
    try {
      final flavor =
          await _channel.invokeMethod<String>('getDistributionFlavor');
      if (flavor == 'play' || flavor == 'direct') return flavor!;
    } catch (_) {
      // Default to play-safe behavior when flavor channel is unavailable.
    }
    return 'play';
  }

  Future<String?> getSigningCertSha256() async {
    if (kIsWeb || currentPlatform != TargetPlatform.android) return null;
    try {
      return await _channel.invokeMethod<String>('getSigningCertSha256');
    } catch (_) {
      return null;
    }
  }

  Future<LinuxInstallType> detectLinuxInstallType() async {
    if (_linuxInstallTypeProvider != null) {
      return _linuxInstallTypeProvider();
    }
    if (kIsWeb || currentPlatform != TargetPlatform.linux) {
      return LinuxInstallType.unknown;
    }
    final appImage = Platform.environment['APPIMAGE'];
    if (appImage != null && appImage.trim().isNotEmpty) {
      return LinuxInstallType.appImage;
    }

    final exe = Platform.resolvedExecutable;
    if (exe.startsWith('/opt/inkmd/')) {
      try {
        final proc = await Process.run(
          'dpkg',
          const <String>['-S', '/opt/inkmd/inkmd'],
        );
        if (proc.exitCode == 0) {
          return LinuxInstallType.deb;
        }
      } catch (_) {
        // dpkg not installed (non-Debian distro)
      }
      return LinuxInstallType.systemRun;
    }

    final home = Platform.environment['HOME'] ?? '';
    if (home.isNotEmpty && exe.startsWith('$home/.local/share/inkmd')) {
      return LinuxInstallType.userTar;
    }

    return LinuxInstallType.unknown;
  }

  bool isRunnableDesktopInstaller(File file) {
    final lower = file.path.toLowerCase();
    if (currentPlatform == TargetPlatform.windows) {
      return lower.endsWith('.exe');
    }
    if (currentPlatform == TargetPlatform.linux) {
      return lower.endsWith('.run') ||
          lower.endsWith('.appimage') ||
          lower.endsWith('.tar.gz');
    }
    return false;
  }

  /// Resolves the app-private update staging directory:
  /// - Linux: `$XDG_CACHE_HOME/inkmd/updates` (mode `0700`)
  /// - Windows: `%LOCALAPPDATA%\InkMD\updates`
  /// - Android: `cacheDir/inkmd_updates`
  Future<Directory> resolveStagingDirectory() async {
    if (_downloadDirProvider != null) {
      final provided = await _downloadDirProvider();
      if (provided != null) {
        if (!await provided.exists()) await provided.create(recursive: true);
        return provided;
      }
    }

    if (currentPlatform == TargetPlatform.android) {
      final cache = await getTemporaryDirectory();
      final updatesDir =
          Directory('${cache.path}${Platform.pathSeparator}inkmd_updates');
      if (!await updatesDir.exists()) await updatesDir.create(recursive: true);
      return updatesDir;
    }

    if (currentPlatform == TargetPlatform.linux) {
      final xdgCache = Platform.environment['XDG_CACHE_HOME'];
      final home = Platform.environment['HOME'];
      final base = (xdgCache != null && xdgCache.trim().isNotEmpty)
          ? xdgCache.trim()
          : ((home != null && home.trim().isNotEmpty)
              ? '$home/.cache'
              : (await getTemporaryDirectory()).path);
      final updatesDir = Directory('$base/inkmd/updates');
      if (!await updatesDir.exists()) {
        await updatesDir.create(recursive: true);
      }
      try {
        await Process.run('chmod', <String>['700', updatesDir.path]);
      } catch (_) {
        // Best effort permission hardening
      }
      return updatesDir;
    }

    if (currentPlatform == TargetPlatform.windows) {
      final localAppData = Platform.environment['LOCALAPPDATA'];
      final base = (localAppData != null && localAppData.trim().isNotEmpty)
          ? localAppData.trim()
          : (await getTemporaryDirectory()).path;
      final updatesDir = Directory('$base\\InkMD\\updates');
      if (!await updatesDir.exists()) {
        await updatesDir.create(recursive: true);
      }
      return updatesDir;
    }

    final temp = await getTemporaryDirectory();
    final updatesDir =
        Directory('${temp.path}${Platform.pathSeparator}inkmd_updates');
    if (!await updatesDir.exists()) await updatesDir.create(recursive: true);
    return updatesDir;
  }

  /// Removes stale `.part` files and outdated installer binaries from the
  /// app-private staging directory on startup.
  Future<void> pruneStaleUpdates({String? keepFilename}) async {
    if (kIsWeb) return;
    try {
      final dir = await resolveStagingDirectory();
      if (!await dir.exists()) return;
      final safeKeep =
          keepFilename != null ? sanitizeAssetFilename(keepFilename) : null;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.isNotEmpty
            ? entity.uri.pathSegments.last
            : '';
        if (safeKeep != null && name == safeKeep) continue;
        try {
          await entity.delete();
        } catch (_) {
          // Ignore locked/transient files
        }
      }
    } catch (_) {
      // Best-effort cleanup
    }
  }

  /// Computes SHA-256 of [file] and verifies size + digest before execution.
  Future<String> verifyFileIntegrity(
    File file, {
    required String expectedSha256,
    int? expectedSizeBytes,
  }) async {
    if (!await file.exists()) {
      throw StateError('Staged update file missing: ${file.path}');
    }
    final actualSize = await file.length();
    if (expectedSizeBytes != null &&
        expectedSizeBytes > 0 &&
        actualSize != expectedSizeBytes) {
      throw StateError(
        'Staged update size mismatch (expected $expectedSizeBytes bytes, got $actualSize bytes).',
      );
    }
    final digest = await sha256.bind(file.openRead()).first;
    final actualHex = digest.toString().toLowerCase();
    if (actualHex != expectedSha256.toLowerCase()) {
      throw StateError(
        'Staged update SHA-256 mismatch (expected $expectedSha256, got $actualHex).',
      );
    }
    return actualHex;
  }

  Future<String?> _detectWindowsScopeFlag() async {
    try {
      final hklm = await Process.run(
        'reg',
        const <String>[
          'query',
          r'HKLM\Software\Microsoft\Windows\CurrentVersion\Uninstall\'
              '$_windowsAppIdKey',
        ],
      );
      if (hklm.exitCode == 0) return '/ALLUSERS';
    } catch (_) {
      // Ignore reg query failure
    }
    try {
      final hkcu = await Process.run(
        'reg',
        const <String>[
          'query',
          r'HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\'
              '$_windowsAppIdKey',
        ],
      );
      if (hkcu.exitCode == 0) return '/CURRENTUSER';
    } catch (_) {
      // Ignore reg query failure
    }
    final exeLower = Platform.resolvedExecutable.toLowerCase();
    if (exeLower.contains(r'\program files\')) {
      return '/ALLUSERS';
    }
    return '/CURRENTUSER';
  }

  Future<bool> launchDesktopInstaller(
    File installerFile, {
    String? expectedSha256,
    int? expectedSizeBytes,
  }) async {
    if (!await installerFile.exists()) {
      throw StateError('Installer file not found: ${installerFile.path}');
    }
    if (!isRunnableDesktopInstaller(installerFile)) {
      return false;
    }

    // TOCTOU re-hash right before executing any staged binary.
    if (expectedSha256 != null && expectedSha256.isNotEmpty) {
      await verifyFileIntegrity(
        installerFile,
        expectedSha256: expectedSha256,
        expectedSizeBytes: expectedSizeBytes,
      );
    }

    if (_desktopInstaller != null) {
      return _desktopInstaller(installerFile.path);
    }

    if (currentPlatform == TargetPlatform.windows) {
      final scopeFlag = await _detectWindowsScopeFlag() ?? '/CURRENTUSER';
      final exePath = Platform.resolvedExecutable;
      final installerPath = installerFile.path;
      final escapedInstaller = installerPath.replaceAll("'", "''");
      final escapedExe = exePath.replaceAll("'", "''");
      final psScript =
          'try { Wait-Process -Id $pid -Timeout 30 -ErrorAction SilentlyContinue } catch {}; '
          "Start-Process -FilePath '$escapedInstaller' "
          "-ArgumentList '/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART','/SP-','/CLOSEAPPLICATIONS','$scopeFlag' "
          '-Wait; '
          "Remove-Item -LiteralPath '$escapedInstaller' -Force -ErrorAction SilentlyContinue; "
          "if (Test-Path -LiteralPath '$escapedExe') { Start-Process -FilePath '$escapedExe' }";
      await Process.start(
        'powershell.exe',
        <String>[
          '-NoProfile',
          '-WindowStyle',
          'Hidden',
          '-ExecutionPolicy',
          'Bypass',
          '-Command',
          psScript,
        ],
        mode: ProcessStartMode.detached,
      );
      return true;
    }

    if (currentPlatform == TargetPlatform.linux) {
      final installType = await detectLinuxInstallType();
      if (installType == LinuxInstallType.deb) {
        return false; // Managed by dpkg/apt
      }

      final lower = installerFile.path.toLowerCase();

      // AppImage atomic replacement in place.
      if (installType == LinuxInstallType.appImage &&
          lower.endsWith('.appimage')) {
        final targetPath = Platform.environment['APPIMAGE']!;
        final targetFile = File(targetPath);
        final stagedSwap = File('$targetPath.new');
        try {
          await installerFile.copy(stagedSwap.path);
          final chmodRes = await Process.run(
            'chmod',
            <String>['755', stagedSwap.path],
          );
          if (chmodRes.exitCode != 0) {
            throw StateError('chmod failed on staged AppImage.');
          }
          await stagedSwap.rename(targetFile.path);
          try {
            await installerFile.delete();
          } catch (_) {
            // Best effort cleanup
          }
          await Process.start(
            targetFile.path,
            const <String>[],
            mode: ProcessStartMode.detached,
          );
          return true;
        } catch (_) {
          if (await stagedSwap.exists()) {
            try {
              await stagedSwap.delete();
            } catch (_) {}
          }
          rethrow;
        }
      }

      // Portable tar.gz atomic swap for user installs (~/.local/share/inkmd).
      if (installType == LinuxInstallType.userTar &&
          lower.endsWith('.tar.gz')) {
        final home = Platform.environment['HOME'] ?? '';
        final appDir = '$home/.local/share/inkmd';
        final script = '''
set -euo pipefail
while kill -0 "$pid" 2>/dev/null; do sleep 0.1; done
TMP_EXTRACT="\$(mktemp -d -t inkmd-upd-XXXXXX)"
cleanup() { rm -rf "\$TMP_EXTRACT"; }
trap cleanup EXIT
tar -xzf "\$1" -C "\$TMP_EXTRACT"
chmod 755 "\$TMP_EXTRACT/bundle/inkmd"
NEW_DIR="$appDir.new.\$\$"
OLD_DIR="$appDir.old.\$\$"
rm -rf "\$NEW_DIR" "\$OLD_DIR"
mv "\$TMP_EXTRACT/bundle" "\$NEW_DIR"
if [[ -e "$appDir" ]]; then mv "$appDir" "\$OLD_DIR"; fi
if mv "\$NEW_DIR" "$appDir"; then
  rm -rf "\$OLD_DIR"
else
  if [[ -e "\$OLD_DIR" ]]; then mv "\$OLD_DIR" "$appDir" || true; fi
  exit 1
fi
rm -f "\$1" || true
nohup "$appDir/inkmd" </dev/null >/dev/null 2>&1 &
''';
        await Process.start(
          'bash',
          <String>['-c', script, '_', installerFile.path],
          mode: ProcessStartMode.detached,
        );
        return true;
      }

      // Self-extracting .run installer (with --wait-pid and noexec bash fallback).
      if (lower.endsWith('.run')) {
        final modeFlag =
            installType == LinuxInstallType.systemRun ? '--system' : '--user';
        final args = <String>[
          '--yes',
          modeFlag,
          '--wait-pid',
          '$pid',
          '--relaunch',
          '--cleanup-file',
          installerFile.path,
        ];
        final chmodRes = await Process.run(
          'chmod',
          <String>['755', installerFile.path],
        );
        final canExecDirectly = chmodRes.exitCode == 0;
        if (canExecDirectly) {
          try {
            await Process.start(
              installerFile.path,
              args,
              mode: ProcessStartMode.detached,
            );
            return true;
          } catch (_) {
            // Fall back to `bash <file>` on noexec filesystems.
          }
        }
        await Process.start(
          'bash',
          <String>[installerFile.path, ...args],
          mode: ProcessStartMode.detached,
        );
        return true;
      }
    }

    return false;
  }

  Future<bool> launchAndroidInstaller(
    File apkFile, {
    String? expectedSha256,
    int? expectedSizeBytes,
  }) async {
    if (!await apkFile.exists()) {
      throw StateError('APK file not found: ${apkFile.path}');
    }
    if (expectedSha256 != null && expectedSha256.isNotEmpty) {
      await verifyFileIntegrity(
        apkFile,
        expectedSha256: expectedSha256,
        expectedSizeBytes: expectedSizeBytes,
      );
    }
    if (_androidInstaller != null) {
      return _androidInstaller(apkFile.path);
    }
    if (kIsWeb || currentPlatform != TargetPlatform.android) {
      return false;
    }
    final flavor = await getDistributionFlavor();
    if (flavor != 'direct') {
      return false;
    }
    return await _channel.invokeMethod<bool>(
          'installApk',
          <String, Object?>{'path': apkFile.path},
        ) ??
        false;
  }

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
      return await _channel.invokeMethod<bool>('canRequestPackageInstalls') ??
          false;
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

  Future<DateTime?> getLastCheckedTime() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_lastCheckedKey);
    return ms != null ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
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
    Map<String, String>? extraHeaders,
    CancelToken? cancelToken,
  }) async {
    var currentUri = initialUri;
    for (var hop = 0; hop <= _maxRedirects; hop++) {
      if (cancelToken?.isCancelled ?? false) {
        throw const DownloadCancelledException();
      }
      if (!isTrustedUpdateUrl(currentUri.toString())) {
        throw StateError('Rejected untrusted update host: $currentUri');
      }

      final request =
          await httpClient.getUrl(currentUri).timeout(httpConnectionTimeout);
      request.followRedirects = false;
      request.headers.set(
        HttpHeaders.userAgentHeader,
        '${InkAppInfo.appName}/${InkAppInfo.version}',
      );
      if (extraHeaders != null) {
        for (final entry in extraHeaders.entries) {
          request.headers.set(entry.key, entry.value);
        }
      }

      final response = await request.close().timeout(responseTimeout);
      if (_isRedirectStatus(response.statusCode)) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.drain<void>();
        if (location == null || location.trim().isEmpty) {
          throw StateError(
            'Redirect response from $currentUri missing Location header',
          );
        }
        final nextUri = currentUri.resolve(location.trim());
        if (!isTrustedUpdateUrl(nextUri.toString())) {
          throw StateError('Update redirected to untrusted host: $nextUri');
        }
        currentUri = nextUri;
        continue;
      }

      return response;
    }

    throw StateError('Exceeded maximum redirects ($_maxRedirects).');
  }

  Future<({int statusCode, String body, String? etag})> _fetchManifestRaw(
    Uri initialUri, {
    String? etag,
    CancelToken? cancelToken,
  }) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      'User-Agent': '${InkAppInfo.appName}/${InkAppInfo.version}',
      if (etag != null && etag.isNotEmpty) 'If-None-Match': etag,
    };

    final injected = _injectedClient;
    if (injected != null) {
      var currentUri = initialUri;
      for (var hop = 0; hop <= _maxRedirects; hop++) {
        if (cancelToken?.isCancelled ?? false) {
          throw const DownloadCancelledException();
        }
        if (!isTrustedUpdateUrl(currentUri.toString())) {
          throw StateError('Rejected untrusted manifest URL: $currentUri');
        }
        final req = http.Request('GET', currentUri)
          ..followRedirects = false
          ..headers.addAll(headers);
        final streamed =
            await injected.send(req).timeout(const Duration(seconds: 12));
        if (_isRedirectStatus(streamed.statusCode)) {
          final location = streamed.headers['location'];
          await streamed.stream.drain<void>();
          if (location == null || location.trim().isEmpty) {
            throw StateError('Manifest redirect missing Location header.');
          }
          final nextUri = currentUri.resolve(location.trim());
          if (!isTrustedUpdateUrl(nextUri.toString())) {
            throw StateError('Manifest redirected to untrusted host: $nextUri');
          }
          currentUri = nextUri;
          continue;
        }
        if (streamed.statusCode == HttpStatus.notModified) {
          await streamed.stream.drain<void>();
          return (
            statusCode: HttpStatus.notModified,
            body: '',
            etag: streamed.headers['etag'] ?? etag,
          );
        }
        final builder = BytesBuilder(copy: false);
        await for (final chunk in streamed.stream) {
          if (cancelToken?.isCancelled ?? false) {
            throw const DownloadCancelledException();
          }
          if (builder.length + chunk.length > kMaxManifestBytes) {
            throw StateError(
              'Update manifest exceeded $kMaxManifestBytes byte limit.',
            );
          }
          builder.add(chunk);
        }
        return (
          statusCode: streamed.statusCode,
          body: utf8.decode(builder.takeBytes()),
          etag: streamed.headers['etag'],
        );
      }
      throw StateError('Exceeded maximum redirects fetching update manifest.');
    }

    final ioClient = createTunedHttpClient();
    try {
      final response = await _openTrustedGet(
        ioClient,
        initialUri,
        responseTimeout: const Duration(seconds: 15),
        extraHeaders: headers,
        cancelToken: cancelToken,
      );
      if (response.statusCode == HttpStatus.notModified) {
        await response.drain<void>();
        return (
          statusCode: HttpStatus.notModified,
          body: '',
          etag: response.headers.value(HttpHeaders.etagHeader) ?? etag,
        );
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        if (cancelToken?.isCancelled ?? false) {
          throw const DownloadCancelledException();
        }
        if (builder.length + chunk.length > kMaxManifestBytes) {
          throw StateError(
            'Update manifest exceeded $kMaxManifestBytes byte limit.',
          );
        }
        builder.add(chunk);
      }
      return (
        statusCode: response.statusCode,
        body: utf8.decode(builder.takeBytes()),
        etag: response.headers.value(HttpHeaders.etagHeader),
      );
    } finally {
      ioClient.close(force: cancelToken?.isCancelled ?? false);
    }
  }

  /// Checks primary signed manifest (`ink-md.vercel.app/updates/latest.json`)
  /// with ETag/304 support and falls back to the GitHub Releases CDN manifest.
  Future<UpdateCheckResult> checkForUpdates({
    bool force = false,
    String? currentVersion,
    CancelToken? cancelToken,
  }) async {
    if (kIsWeb) {
      return const UpdateCheckResult(outcome: UpdateCheckOutcome.upToDate);
    }

    final resolvedVersion = currentVersion != null
        ? normalizeVersionTag(currentVersion)
        : await getCurrentVersion();

    final flavor = await getDistributionFlavor();
    if (currentPlatform == TargetPlatform.android && flavor == 'play') {
      return UpdateCheckResult(
        outcome: UpdateCheckOutcome.managedExternally,
        distributionFlavor: flavor,
        checkedAt: DateTime.now(),
      );
    }

    final linuxType = await detectLinuxInstallType();

    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final lastMs = prefs.getInt(_lastCheckedKey);
    if (!force && lastMs != null) {
      final lastChecked = DateTime.fromMillisecondsSinceEpoch(lastMs);
      if (now.difference(lastChecked) < cooldownDuration) {
        return UpdateCheckResult(
          outcome: UpdateCheckOutcome.skippedByCooldown,
          checkedAt: lastChecked,
          linuxInstallType: linuxType,
          distributionFlavor: flavor,
        );
      }
    }

    final savedEtag = force ? null : prefs.getString(_manifestEtagKey);
    final candidateUrls = <String>[
      _primaryManifestUrl,
      if (_fallbackManifestUrl != _primaryManifestUrl) _fallbackManifestUrl,
    ];

    Object? lastError;
    for (var i = 0; i < candidateUrls.length; i++) {
      final url = candidateUrls[i];
      final uri = Uri.tryParse(url);
      if (uri == null || !isTrustedUpdateUrl(url)) {
        lastError = StateError('Untrusted manifest URL: $url');
        continue;
      }

      try {
        final response = await _fetchManifestRaw(
          uri,
          etag: i == 0 ? savedEtag : null,
          cancelToken: cancelToken,
        );

        if (response.statusCode == HttpStatus.notModified) {
          await prefs.setInt(_lastCheckedKey, now.millisecondsSinceEpoch);
          return UpdateCheckResult(
            outcome: UpdateCheckOutcome.notModified,
            checkedAt: now,
            linuxInstallType: linuxType,
            distributionFlavor: flavor,
          );
        }

        if (response.statusCode != HttpStatus.ok) {
          lastError = StateError(
            'Update manifest at ${uri.host} returned HTTP ${response.statusCode}',
          );
          continue;
        }

        final manifest = await parseAndVerifyUpdateManifest(
          response.body,
          publicKeyBase64: _publicKeyBase64,
        );

        await prefs.setInt(_lastCheckedKey, now.millisecondsSinceEpoch);
        if (i == 0 && response.etag != null && response.etag!.isNotEmpty) {
          await prefs.setString(_manifestEtagKey, response.etag!);
        }

        final release = GitHubRelease.fromManifest(manifest);
        if (release.draft || release.prerelease) {
          return UpdateCheckResult(
            outcome: UpdateCheckOutcome.upToDate,
            release: release,
            manifest: manifest,
            checkedAt: now,
            linuxInstallType: linuxType,
            distributionFlavor: flavor,
            signatureVerified: manifest.signatureVerified,
          );
        }

        if (compareSemver(manifest.version, resolvedVersion) <= 0) {
          return UpdateCheckResult(
            outcome: UpdateCheckOutcome.upToDate,
            release: release,
            manifest: manifest,
            checkedAt: now,
            linuxInstallType: linuxType,
            distributionFlavor: flavor,
            signatureVerified: manifest.signatureVerified,
          );
        }

        if (currentPlatform == TargetPlatform.linux &&
            linuxType == LinuxInstallType.deb) {
          return UpdateCheckResult(
            outcome: UpdateCheckOutcome.managedExternally,
            release: release,
            manifest: manifest,
            checkedAt: now,
            linuxInstallType: linuxType,
            distributionFlavor: flavor,
            signatureVerified: manifest.signatureVerified,
          );
        }

        final abi = await getAndroidAbi();
        final manifestAsset = manifest.selectAsset(
          platform: currentPlatform,
          androidAbi: abi,
          preferAppImage: linuxType == LinuxInstallType.appImage,
          preferTarGz: linuxType == LinuxInstallType.userTar,
        );
        final matchedAsset = manifestAsset != null
            ? ReleaseAsset.fromManifest(manifestAsset)
            : selectPlatformAsset(
                release.assets,
                currentPlatform,
                androidAbi: abi,
                linuxInstallType: linuxType,
              );

        return UpdateCheckResult(
          outcome: UpdateCheckOutcome.updateAvailable,
          release: release,
          manifest: manifest,
          matchedAsset: matchedAsset,
          checkedAt: now,
          linuxInstallType: linuxType,
          distributionFlavor: flavor,
          signatureVerified: manifest.signatureVerified,
        );
      } on DownloadCancelledException {
        rethrow;
      } catch (e) {
        lastError = e;
      }
    }

    return UpdateCheckResult(
      outcome: UpdateCheckOutcome.error,
      errorMessage: 'Unable to check for updates: $lastError',
      linuxInstallType: linuxType,
      distributionFlavor: flavor,
    );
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
      if (!force &&
          (elapsedMs - lastEmitMs) < progressThrottleInterval.inMilliseconds) {
        return;
      }
      lastEmitMs = elapsedMs;

      final deltaMs = elapsedMs - lastRateSampleMs;
      if (deltaMs >= progressThrottleInterval.inMilliseconds &&
          receivedBytes > lastRateBytes) {
        final instantBps = (receivedBytes - lastRateBytes) / (deltaMs / 1000.0);
        smoothedBps = smoothedBps <= 0
            ? instantBps
            : (smoothedBps * 0.65) + (instantBps * 0.35);
        lastRateSampleMs = elapsedMs;
        lastRateBytes = receivedBytes;
      } else if (smoothedBps <= 0) {
        final elapsedSec = stopwatch.elapsedMicroseconds / 1000000.0;
        if (elapsedSec >= 0.001) {
          smoothedBps = receivedBytes / elapsedSec;
        }
      }

      final ratio =
          totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;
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
          unawaited(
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
            ),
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
        // Propagated or superseded by cancellation
      }
      buffer.clear();
      await raf.close();
      if (deletePartOnExit && await partFile.exists()) {
        await partFile.delete();
      }
    }
  }

  /// Downloads [asset] into the app-private staging directory, verifies exact
  /// byte length + SHA-256 against the signed manifest entry, and atomically
  /// renames the `.part` file into place.
  Future<VerifiedDownloadResult> downloadAndStageAsset({
    required GitHubRelease release,
    required ReleaseAsset asset,
    void Function(DownloadProgress progress)? onProgress,
    void Function(UpdateDownloadStage stage)? onStage,
    CancelToken? cancelToken,
  }) async {
    if (!isTrustedUpdateUrl(asset.downloadUrl)) {
      throw StateError(
        'Rejected untrusted asset download URL: ${asset.downloadUrl}',
      );
    }
    final expectedSha = asset.sha256?.trim().toLowerCase() ?? '';
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(expectedSha)) {
      throw StateError(
        'Missing SHA-256 digest for ${asset.name}; update blocked for security.',
      );
    }
    if (cancelToken?.isCancelled ?? false) {
      throw const DownloadCancelledException();
    }

    final ioClient = _injectedClient == null ? createTunedHttpClient() : null;
    void closeIoOnCancel() => ioClient?.close(force: true);
    if (ioClient != null) {
      cancelToken?.addListener(closeIoOnCancel);
    }

    File? partFile;
    try {
      onStage?.call(UpdateDownloadStage.downloading);
      final dir = await resolveStagingDirectory();
      final safeName = sanitizeAssetFilename(asset.name);
      partFile = File('${dir.path}${Platform.pathSeparator}$safeName.part');
      final finalFile = File('${dir.path}${Platform.pathSeparator}$safeName');
      if (await partFile.exists()) await partFile.delete();

      final injected = _injectedClient;
      if (injected != null) {
        var currentUri = Uri.parse(asset.downloadUrl);
        http.StreamedResponse? streamed;
        for (var hop = 0; hop <= _maxRedirects; hop++) {
          if (cancelToken?.isCancelled ?? false) {
            throw const DownloadCancelledException();
          }
          if (!isTrustedUpdateUrl(currentUri.toString())) {
            throw StateError(
                'Download redirected to untrusted host: $currentUri');
          }
          final req = http.Request('GET', currentUri)
            ..followRedirects = false
            ..headers['User-Agent'] =
                '${InkAppInfo.appName}/${InkAppInfo.version}';
          final res =
              await injected.send(req).timeout(const Duration(minutes: 5));
          if (_isRedirectStatus(res.statusCode)) {
            final loc = res.headers['location'];
            await res.stream.drain<void>();
            if (loc == null || loc.trim().isEmpty) {
              throw StateError('Asset redirect missing Location header.');
            }
            final next = currentUri.resolve(loc.trim());
            if (!isTrustedUpdateUrl(next.toString())) {
              throw StateError('Download redirected to untrusted host: $next');
            }
            currentUri = next;
            continue;
          }
          streamed = res;
          break;
        }
        if (streamed == null) {
          throw StateError('Exceeded maximum redirects downloading asset.');
        }
        if (streamed.statusCode != HttpStatus.ok) {
          await streamed.stream.drain<void>();
          throw StateError('Download failed with HTTP ${streamed.statusCode}');
        }
        final headerLen =
            (streamed.contentLength ?? 0) > 0 ? streamed.contentLength! : 0;
        final totalBytes = asset.sizeBytes > 0 ? asset.sizeBytes : headerLen;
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
        if (response.statusCode != HttpStatus.ok) {
          await response.drain<void>();
          throw StateError('Download failed with HTTP ${response.statusCode}');
        }
        final headerLen =
            response.contentLength > 0 ? response.contentLength : 0;
        final totalBytes = asset.sizeBytes > 0 ? asset.sizeBytes : headerLen;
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
      final actualSha = await verifyFileIntegrity(
        partFile,
        expectedSha256: expectedSha,
        expectedSizeBytes: asset.sizeBytes > 0 ? asset.sizeBytes : null,
      );
      final actualSize = await partFile.length();

      if (await finalFile.exists()) await finalFile.delete();
      await partFile.rename(finalFile.path);

      onStage?.call(UpdateDownloadStage.verifiedAndReady);
      return VerifiedDownloadResult(
        file: finalFile,
        sha256Hex: actualSha,
        sizeBytes: actualSize,
        androidInstallLaunched: false,
        signatureVerified: release.signatureVerified,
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
