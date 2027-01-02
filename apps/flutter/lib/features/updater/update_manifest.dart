import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

/// Compile-time Ed25519 public key (base64-encoded raw 32-byte key) injected via
/// `--dart-define=UPDATE_SIGNING_PUBLIC_KEY=<base64>` in CI/production builds.
const String kUpdateSigningPublicKeyBase64 = String.fromEnvironment(
  'UPDATE_SIGNING_PUBLIC_KEY',
  defaultValue: '',
);

/// Maximum allowed size of an update manifest response (256 KB).
const int kMaxManifestBytes = 256 * 1024;

/// Strictly allowlisted HTTPS hosts for signed update manifests and binaries.
const Set<String> kTrustedUpdateHosts = {
  'github.com',
  'objects.githubusercontent.com',
  'release-assets.githubusercontent.com',
  'ink-md.vercel.app',
};

/// Returns `true` iff [rawUrl] is HTTPS, port 443 (implicit or explicit),
/// contains no userinfo, and matches [kTrustedUpdateHosts] exactly.
bool isTrustedUpdateUrl(String rawUrl) {
  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null) return false;
  if (uri.scheme.toLowerCase() != 'https') return false;
  if (uri.userInfo.isNotEmpty) return false;
  if (uri.hasPort && uri.port != 443) return false;
  final host = uri.host.toLowerCase();
  if (host.isEmpty) return false;
  return kTrustedUpdateHosts.contains(host);
}

String normalizeVersionTag(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '0.0.0';
  return trimmed.replaceFirst(RegExp(r'^[vV]+'), '').split('+').first;
}

/// Compares semantic versions `a` and `b` according to SemVer 2.0.0 §11.
/// Handles numeric prerelease segments properly (`beta.10 > beta.2`).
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

  final maxCore = coreA.length > coreB.length ? coreA.length : coreB.length;
  for (var i = 0; i < maxCore; i++) {
    final numA = i < coreA.length ? coreA[i] : 0;
    final numB = i < coreB.length ? coreB[i] : 0;
    if (numA != numB) return numA.compareTo(numB);
  }

  final preA = dashA >= 0 ? cleanA.substring(dashA + 1) : '';
  final preB = dashB >= 0 ? cleanB.substring(dashB + 1) : '';
  if (preA.isEmpty && preB.isEmpty) return 0;
  if (preA.isEmpty) return 1; // Stable > pre-release
  if (preB.isEmpty) return -1;

  final partsA = preA.split('.');
  final partsB = preB.split('.');
  final minParts =
      partsA.length < partsB.length ? partsA.length : partsB.length;
  final digitsOnly = RegExp(r'^[0-9]+$');

  for (var i = 0; i < minParts; i++) {
    final idA = partsA[i];
    final idB = partsB[i];
    if (idA == idB) continue;

    final isNumA = digitsOnly.hasMatch(idA);
    final isNumB = digitsOnly.hasMatch(idB);
    if (isNumA && isNumB) {
      final intA = int.tryParse(idA) ?? 0;
      final intB = int.tryParse(idB) ?? 0;
      if (intA != intB) return intA.compareTo(intB);
      continue;
    }
    if (isNumA != isNumB) {
      return isNumA ? -1 : 1; // Numeric identifiers have lower precedence
    }
    return idA.compareTo(idB);
  }

  return partsA.length.compareTo(partsB.length);
}

/// Asset descriptor inside a signed `update.json` manifest (matching
/// `scripts/sign_update_manifest.py`).
class ManifestAsset {
  final String key;
  final String name;
  final String url;
  final String sha256;
  final int sizeBytes;
  final String platform;
  final String arch;
  final String kind;

  const ManifestAsset({
    required this.key,
    required this.name,
    required this.url,
    required this.sha256,
    required this.sizeBytes,
    this.platform = '',
    this.arch = '',
    this.kind = '',
  });

  factory ManifestAsset.fromJson(String key, Map<String, dynamic> json) {
    final url = (json['url'] as String?) ?? '';
    final rawName = (json['name'] as String?) ?? '';
    final fallbackName = key.contains('.')
        ? key
        : (Uri.tryParse(url)?.pathSegments.isNotEmpty == true
            ? Uri.parse(url).pathSegments.last
            : '$key.bin');
    final rawSize = json['sizeBytes'];
    final sizeBytes =
        rawSize is int ? rawSize : (rawSize is num ? rawSize.toInt() : 0);
    return ManifestAsset(
      key: key,
      name: rawName.isNotEmpty ? rawName : fallbackName,
      url: url,
      sha256: ((json['sha256'] as String?) ?? '').trim().toLowerCase(),
      sizeBytes: sizeBytes,
      platform: ((json['platform'] as String?) ?? '').trim().toLowerCase(),
      arch: ((json['arch'] as String?) ?? '').trim().toLowerCase(),
      kind: ((json['kind'] as String?) ?? '').trim().toLowerCase(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'url': url,
        'sha256': sha256,
        'sizeBytes': sizeBytes,
        if (platform.isNotEmpty) 'platform': platform,
        if (arch.isNotEmpty) 'arch': arch,
        if (kind.isNotEmpty) 'kind': kind,
      };
}

/// Canonical manifest published at:
/// - Primary: `https://ink-md.vercel.app/updates/latest.json`
/// - Fallback: `https://github.com/Crystal-Studio-Labs/InkMD/releases/latest/download/update.json`
class UpdateManifest {
  final int schemaVersion;
  final String version;
  final int buildNumber;
  final String channel;
  final DateTime? publishedAt;
  final String notes;
  final String? notesUrl;
  final String minSupportedVersion;
  final Map<String, ManifestAsset> assets;
  final bool signatureVerified;

  const UpdateManifest({
    this.schemaVersion = 1,
    required this.version,
    required this.buildNumber,
    required this.channel,
    required this.publishedAt,
    required this.notes,
    this.notesUrl,
    required this.minSupportedVersion,
    required this.assets,
    this.signatureVerified = false,
  });

  String get normalizedVersion => normalizeVersionTag(version);

  factory UpdateManifest.fromJson(
    Map<String, dynamic> json, {
    bool signatureVerified = false,
  }) {
    final rawAssets = json['assets'];
    final parsedAssets = <String, ManifestAsset>{};
    if (rawAssets is Map) {
      for (final entry in rawAssets.entries) {
        final key = entry.key.toString();
        final value = entry.value;
        if (value is Map) {
          final map = value.map(
            (k, v) => MapEntry<String, dynamic>(k.toString(), v),
          );
          final asset = ManifestAsset.fromJson(key, map);
          if (asset.url.isNotEmpty &&
              RegExp(r'^[a-f0-9]{64}$').hasMatch(asset.sha256) &&
              asset.sizeBytes >= 0) {
            parsedAssets[key] = asset;
          }
        }
      }
    }

    final rawBuild = json['buildNumber'];
    final buildNumber =
        rawBuild is int ? rawBuild : (rawBuild is num ? rawBuild.toInt() : 0);
    final rawSchema = json['schemaVersion'];
    final schemaVersion = rawSchema is int
        ? rawSchema
        : (rawSchema is num ? rawSchema.toInt() : 1);
    final rawDate = json['releaseDate'] ?? json['publishedAt'];

    return UpdateManifest(
      schemaVersion: schemaVersion,
      version: (json['version'] as String?) ?? '',
      buildNumber: buildNumber,
      channel: (json['channel'] as String?) ?? 'stable',
      publishedAt: rawDate is String ? DateTime.tryParse(rawDate) : null,
      notes: (json['notes'] as String?) ?? '',
      notesUrl: json['notesUrl'] as String?,
      minSupportedVersion: (json['minSupportedVersion'] as String?) ?? '0.0.0',
      assets: parsedAssets,
      signatureVerified: signatureVerified,
    );
  }

  /// Selects the best trusted asset for [platform], [preferAppImage],
  /// [preferTarGz], and [androidAbi]. Supports both `sign_update_manifest.py`
  /// metadata (`platform`/`arch`/`kind`) and legacy key/filename matching.
  ManifestAsset? selectAsset({
    required TargetPlatform platform,
    String? androidAbi,
    bool preferAppImage = false,
    bool preferTarGz = false,
  }) {
    final trusted = <String, ManifestAsset>{};
    for (final entry in assets.entries) {
      if (isTrustedUpdateUrl(entry.value.url)) {
        trusted[entry.key] = entry.value;
      }
    }
    if (trusted.isEmpty) return null;

    if (platform == TargetPlatform.android) {
      final apks = trusted.values
          .where(
            (a) =>
                (a.platform == 'android' &&
                    (a.kind == 'apk-direct' || a.kind == 'apk')) ||
                a.name.toLowerCase().endsWith('.apk'),
          )
          .toList();
      if (apks.isEmpty) return null;

      if (androidAbi != null && androidAbi.isNotEmpty) {
        final rawAbi = androidAbi.toLowerCase();
        final normAbi = rawAbi.replaceAll('-', '_');
        for (final asset in apks) {
          if (asset.arch == rawAbi ||
              asset.key.toLowerCase().contains(rawAbi) ||
              asset.key.toLowerCase().contains(normAbi)) {
            return asset;
          }
        }
      }
      for (final asset in apks) {
        if (asset.arch == 'universal' ||
            asset.key.toLowerCase().contains('universal') ||
            asset.name.toLowerCase().contains('universal')) {
          return asset;
        }
      }
      return apks.first;
    }

    if (platform == TargetPlatform.windows) {
      for (final asset in trusted.values) {
        if (asset.platform == 'windows' && asset.kind == 'installer') {
          return asset;
        }
      }
      for (final key in const ['windows_x64_setup', 'windows_setup']) {
        final match = trusted[key];
        if (match != null) return match;
      }
      for (final asset in trusted.values) {
        if (asset.name.toLowerCase().endsWith('-setup.exe')) return asset;
      }
      return null;
    }

    if (platform == TargetPlatform.linux) {
      if (preferAppImage) {
        for (final asset in trusted.values) {
          if (asset.kind == 'appimage' ||
              asset.name.toLowerCase().endsWith('.appimage')) {
            return asset;
          }
        }
      }
      if (preferTarGz) {
        for (final asset in trusted.values) {
          if (asset.kind == 'tarball' ||
              asset.name.toLowerCase().endsWith('.tar.gz')) {
            return asset;
          }
        }
      }
      for (final asset in trusted.values) {
        if (asset.kind == 'run' ||
            asset.name.toLowerCase().endsWith('-setup.run')) {
          return asset;
        }
      }
      for (final key in const [
        'linux_x64_run',
        'linux_x64_tar',
        'linux_x64_appimage',
      ]) {
        final match = trusted[key];
        if (match != null) return match;
      }
      for (final asset in trusted.values) {
        final lower = asset.name.toLowerCase();
        if (lower.endsWith('-setup.run') ||
            lower.endsWith('.tar.gz') ||
            lower.endsWith('.appimage')) {
          return asset;
        }
      }
      return null;
    }

    return null;
  }
}

/// Recursively encodes JSON values with sorted object keys so Ed25519
/// signature verification is deterministic across generators and parsers.
String canonicalJsonEncode(Object? value) {
  Object? normalize(Object? v) {
    if (v is Map) {
      final keys = v.keys.map((k) => k.toString()).toList()..sort();
      return <String, Object?>{
        for (final k in keys) k: normalize(v[k]),
      };
    }
    if (v is List) {
      return v.map(normalize).toList();
    }
    return v;
  }

  return jsonEncode(normalize(value));
}

/// Verifies an Ed25519 signature over [messageBytes] using a base64 raw
/// 32-byte public key or RFC 8410 SPKI DER/PEM public key.
Future<bool> verifyEd25519Signature({
  required List<int> messageBytes,
  required String signatureBase64,
  required String publicKeyBase64,
}) async {
  try {
    final cleanedKey = publicKeyBase64
        .trim()
        .replaceAll('-----BEGIN PUBLIC KEY-----', '')
        .replaceAll('-----END PUBLIC KEY-----', '')
        .replaceAll(RegExp(r'\s+'), '');
    var publicKeyBytes = base64Decode(cleanedKey);
    // Unwrap 12-byte RFC 8410 Ed25519 SubjectPublicKeyInfo prefix if present.
    if (publicKeyBytes.length == 44 &&
        publicKeyBytes[0] == 0x30 &&
        publicKeyBytes[1] == 0x2a) {
      publicKeyBytes = publicKeyBytes.sublist(12);
    }
    final signatureBytes = base64Decode(signatureBase64.trim());
    if (publicKeyBytes.length != 32 || signatureBytes.length != 64) {
      return false;
    }
    final algorithm = Ed25519();
    final publicKey = SimplePublicKey(
      publicKeyBytes,
      type: KeyPairType.ed25519,
    );
    final signature = Signature(signatureBytes, publicKey: publicKey);
    return await algorithm.verify(messageBytes, signature: signature);
  } catch (_) {
    return false;
  }
}

/// Parses and (when [publicKeyBase64] is non-empty) strictly verifies an
/// Ed25519-signed `update.json` manifest string.
///
/// Supported formats:
/// 1. Envelope: `{ "payload": "<raw-json-string>", "signature": "<base64>" }`
/// 2. Inline:   `{ "version": "...", ..., "signature": "<base64>" }`
Future<UpdateManifest> parseAndVerifyUpdateManifest(
  String rawJson, {
  String publicKeyBase64 = kUpdateSigningPublicKeyBase64,
}) async {
  if (utf8.encode(rawJson).length > kMaxManifestBytes) {
    throw StateError(
        'Update manifest exceeds maximum allowed size ($kMaxManifestBytes bytes).');
  }

  final decoded = jsonDecode(rawJson);
  if (decoded is! Map) {
    throw StateError('Update manifest must be a JSON object.');
  }
  final root =
      decoded.map((k, v) => MapEntry<String, dynamic>(k.toString(), v));

  final hasKey = publicKeyBase64.trim().isNotEmpty;
  final rawSignature = root['signature'];
  final signatureBase64 = rawSignature is String ? rawSignature.trim() : '';

  Map<String, dynamic> manifestMap;
  List<int> signedBytes;

  final rawPayload = root['payload'];
  if (rawPayload is String) {
    signedBytes = utf8.encode(rawPayload);
    final payloadDecoded = jsonDecode(rawPayload);
    if (payloadDecoded is! Map) {
      throw StateError('Signed manifest payload must decode to a JSON object.');
    }
    manifestMap = payloadDecoded.map(
      (k, v) => MapEntry<String, dynamic>(k.toString(), v),
    );
  } else {
    final unsignedCopy = Map<String, dynamic>.from(root)..remove('signature');
    signedBytes = utf8.encode(canonicalJsonEncode(unsignedCopy));
    manifestMap = unsignedCopy;
  }

  var verified = false;
  if (hasKey) {
    if (signatureBase64.isEmpty) {
      throw StateError(
          'Unsigned update manifest rejected (Ed25519 signature required).');
    }
    verified = await verifyEd25519Signature(
      messageBytes: signedBytes,
      signatureBase64: signatureBase64,
      publicKeyBase64: publicKeyBase64,
    );
    if (!verified) {
      throw StateError(
          'Update manifest Ed25519 signature verification failed.');
    }
  }

  final manifest = UpdateManifest.fromJson(
    manifestMap,
    signatureVerified: verified,
  );
  if (manifest.version.trim().isEmpty) {
    throw StateError('Update manifest missing required version field.');
  }
  return manifest;
}
