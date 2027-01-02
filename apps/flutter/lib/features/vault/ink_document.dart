import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../../core/filename_utils.dart';

class InkDocument {
  final String id;
  final String title;
  final String content;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? storageFilename;
  final String? driveFileId;
  final DateTime? lastSyncedAt;
  final String? syncedHash;
  final String? externalPath;
  final bool pendingDriveSync;
  final DateTime? deletedAt;

  const InkDocument({
    required this.id,
    required this.title,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    this.storageFilename,
    this.driveFileId,
    this.lastSyncedAt,
    this.syncedHash,
    this.externalPath,
    this.pendingDriveSync = false,
    this.deletedAt,
  });

  bool get isDeleted => deletedAt != null;

  bool get isUntitled => isUntitledTitle(title);

  /// Stable fallback filename when [storageFilename] has not yet been assigned.
  String get effectiveStorageFilename {
    final stored = storageFilename?.trim();
    if (stored != null && stored.isNotEmpty) return stored;
    return '${sanitizeFilename(id, fallback: 'note')}.md';
  }

  InkDocument copyWith({
    String? title,
    String? content,
    DateTime? updatedAt,
    String? storageFilename,
    bool clearStorageFilename = false,
    String? driveFileId,
    bool clearDriveFileId = false,
    DateTime? lastSyncedAt,
    bool clearLastSyncedAt = false,
    String? syncedHash,
    bool clearSyncedHash = false,
    String? externalPath,
    bool clearExternalPath = false,
    bool? pendingDriveSync,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return InkDocument(
      id: id,
      title: title ?? this.title,
      content: content ?? this.content,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      storageFilename: clearStorageFilename
          ? null
          : (storageFilename ?? this.storageFilename),
      driveFileId: clearDriveFileId ? null : (driveFileId ?? this.driveFileId),
      lastSyncedAt:
          clearLastSyncedAt ? null : (lastSyncedAt ?? this.lastSyncedAt),
      syncedHash: clearSyncedHash ? null : (syncedHash ?? this.syncedHash),
      externalPath:
          clearExternalPath ? null : (externalPath ?? this.externalPath),
      pendingDriveSync: pendingDriveSync ?? this.pendingDriveSync,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }

  /// Full document JSON representation (including [content]).
  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        if (storageFilename != null) 'storageFilename': storageFilename,
        if (driveFileId != null) 'driveFileId': driveFileId,
        if (lastSyncedAt != null)
          'lastSyncedAt': lastSyncedAt!.toIso8601String(),
        if (syncedHash != null) 'syncedHash': syncedHash,
        if (externalPath != null) 'externalPath': externalPath,
        if (pendingDriveSync) 'pendingDriveSync': pendingDriveSync,
        if (deletedAt != null) 'deletedAt': deletedAt!.toIso8601String(),
      };

  /// Lightweight metadata-only representation stored in `vault_index.json`.
  Map<String, dynamic> toIndexJson() => {
        'id': id,
        'title': title,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        if (storageFilename != null) 'storageFilename': storageFilename,
        if (driveFileId != null) 'driveFileId': driveFileId,
        if (lastSyncedAt != null)
          'lastSyncedAt': lastSyncedAt!.toIso8601String(),
        if (syncedHash != null) 'syncedHash': syncedHash,
        if (externalPath != null) 'externalPath': externalPath,
        if (pendingDriveSync) 'pendingDriveSync': pendingDriveSync,
        if (deletedAt != null) 'deletedAt': deletedAt!.toIso8601String(),
      };

  factory InkDocument.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now().toUtc();
    return InkDocument(
      id: json['id'] as String,
      title: (json['title'] as String?) ?? 'untitled',
      content: (json['content'] as String?) ?? '',
      createdAt: _parseDate(json['createdAt']) ?? now,
      updatedAt: _parseDate(json['updatedAt']) ?? now,
      storageFilename: json['storageFilename'] as String?,
      driveFileId: json['driveFileId'] as String?,
      lastSyncedAt: _parseDate(json['lastSyncedAt']),
      syncedHash: json['syncedHash'] as String?,
      externalPath: json['externalPath'] as String?,
      pendingDriveSync: (json['pendingDriveSync'] as bool?) ?? false,
      deletedAt: _parseDate(json['deletedAt']),
    );
  }

  factory InkDocument.fromIndexJson(
    Map<String, dynamic> json, {
    required String content,
  }) {
    final now = DateTime.now().toUtc();
    return InkDocument(
      id: json['id'] as String,
      title: (json['title'] as String?) ?? 'untitled',
      content: content,
      createdAt: _parseDate(json['createdAt']) ?? now,
      updatedAt: _parseDate(json['updatedAt']) ?? now,
      storageFilename: json['storageFilename'] as String?,
      driveFileId: json['driveFileId'] as String?,
      lastSyncedAt: _parseDate(json['lastSyncedAt']),
      syncedHash: json['syncedHash'] as String?,
      externalPath: json['externalPath'] as String?,
      pendingDriveSync: (json['pendingDriveSync'] as bool?) ?? false,
      deletedAt: _parseDate(json['deletedAt']),
    );
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is! String || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  /// Computes a UTF-8 SHA-256 lowercase hex digest matching Web's content hash.
  static String computeContentHash(String content) {
    return sha256.convert(utf8.encode(content)).toString();
  }

  /// Returns `true` when [hash] matches the legacy v1.0.3 32-bit FNV-1a format.
  static bool isLegacyContentHash(String? hash) {
    return hash != null && hash.length == 8;
  }
}
