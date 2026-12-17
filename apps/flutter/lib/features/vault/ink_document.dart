import 'dart:convert';

class InkDocument {
  final String id;
  final String title;
  final String content;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? driveFileId;
  final DateTime? lastSyncedAt;
  final String? syncedHash;
  final String? externalPath;

  const InkDocument({
    required this.id,
    required this.title,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    this.driveFileId,
    this.lastSyncedAt,
    this.syncedHash,
    this.externalPath,
  });

  InkDocument copyWith({
    String? title,
    String? content,
    DateTime? updatedAt,
    String? driveFileId,
    DateTime? lastSyncedAt,
    String? syncedHash,
    String? externalPath,
  }) {
    return InkDocument(
      id: id,
      title: title ?? this.title,
      content: content ?? this.content,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      driveFileId: driveFileId ?? this.driveFileId,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      syncedHash: syncedHash ?? this.syncedHash,
      externalPath: externalPath ?? this.externalPath,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        if (driveFileId != null) 'driveFileId': driveFileId,
        if (lastSyncedAt != null) 'lastSyncedAt': lastSyncedAt!.toIso8601String(),
        if (syncedHash != null) 'syncedHash': syncedHash,
        if (externalPath != null) 'externalPath': externalPath,
      };

  factory InkDocument.fromJson(Map<String, dynamic> json) {
    return InkDocument(
      id: json['id'] as String,
      title: json['title'] as String,
      content: json['content'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      driveFileId: json['driveFileId'] as String?,
      lastSyncedAt: json['lastSyncedAt'] != null
          ? DateTime.parse(json['lastSyncedAt'] as String)
          : null,
      syncedHash: json['syncedHash'] as String?,
      externalPath: json['externalPath'] as String?,
    );
  }

  static String computeContentHash(String content) {
    int hash = 0x811c9dc5;
    final units = utf8.encode(content);
    for (final byte in units) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
}
