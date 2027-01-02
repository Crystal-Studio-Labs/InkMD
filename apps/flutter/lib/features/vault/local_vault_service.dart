import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/filename_utils.dart';
import 'ink_document.dart';

class VaultLoadResult {
  final List<InkDocument> documents;
  final List<InkDocument> tombstones;
  final String? activeDocId;
  final bool recoveredFromCorruption;
  final bool migratedFromLegacyPrefs;
  final String? warning;

  const VaultLoadResult({
    required this.documents,
    this.tombstones = const [],
    this.activeDocId,
    this.recoveredFromCorruption = false,
    this.migratedFromLegacyPrefs = false,
    this.warning,
  });

  List<InkDocument> get allDocuments => [...documents, ...tombstones];
}

class VaultSaveResult {
  final bool ok;
  final InkDocument document;
  final bool externalWriteOk;
  final String? writtenPath;
  final String? error;

  const VaultSaveResult({
    required this.ok,
    required this.document,
    this.externalWriteOk = true,
    this.writtenPath,
    this.error,
  });
}

/// Lightweight ID-keyed local vault storing metadata in `vault_index.json`
/// and each note as its own atomically written `.md` file on disk.
class LocalVaultService {
  static const String indexFilename = 'vault_index.json';
  static const int indexSchemaVersion = 2;
  static const String legacyVaultPrefsKey = 'inkmd_flutter_vault_v1';
  static const String _customDirKey = 'inkmd_offline_vault_dir';
  static const int defaultMaxReadBytes = 5 * 1024 * 1024; // 5 MB

  final bool enableDiskIo;
  final String? overrideDirectoryPath;

  const LocalVaultService({
    this.enableDiskIo = true,
    this.overrideDirectoryPath,
  });

  Future<String?> getWorkspaceDirectoryPath() async {
    if (kIsWeb) return 'IndexedDB Offline Storage';
    if (!enableDiskIo) return 'Memory Vault (Test)';
    final override = overrideDirectoryPath;
    if (override != null && override.trim().isNotEmpty) {
      return override;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final custom = prefs.getString(_customDirKey);
      if (custom != null && custom.isNotEmpty) {
        return custom;
      }
    } catch (_) {
      // SharedPreferences unavailable in pure Dart unit tests
    }
    try {
      final appDocs = await getApplicationDocumentsDirectory();
      return '${appDocs.path}${Platform.pathSeparator}InkMD';
    } catch (_) {
      return null;
    }
  }

  Future<bool> hasCustomWorkspaceFolder() async {
    if (overrideDirectoryPath != null &&
        overrideDirectoryPath!.trim().isNotEmpty) {
      return true;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final custom = prefs.getString(_customDirKey);
      return custom != null && custom.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<String?> pickAndAuthorizeWorkspaceDirectory() async {
    if (kIsWeb) return null;
    final selected = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Choose Offline Markdown Folder',
    );
    if (selected == null || selected.isEmpty) return null;

    try {
      final dir = Directory(selected);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final probe =
          File('$selected${Platform.pathSeparator}.inkmd_write_check');
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_customDirKey, selected);
      return selected;
    } catch (_) {
      return null;
    }
  }

  Future<void> clearCustomWorkspaceDirectory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_customDirKey);
    } catch (_) {}
  }

  Future<Directory?> _resolveWritableDirectory() async {
    if (kIsWeb || !enableDiskIo) return null;
    final path = await getWorkspaceDirectoryPath();
    if (path == null || path.trim().isEmpty) return null;
    try {
      final dir = Directory(path);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    } catch (_) {
      return null;
    }
  }

  Future<void> ensureDefaultVaultDirectory() async {
    await _resolveWritableDirectory();
  }

  Future<void> _writeFileAtomic(File target, String content) async {
    final parent = target.parent;
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }
    final tmpPath =
        '${target.path}.inkmd-$pid-${DateTime.now().microsecondsSinceEpoch}.tmp';
    final tmpFile = File(tmpPath);
    try {
      await tmpFile.writeAsString(content, flush: true);
      try {
        await tmpFile.rename(target.path);
      } on FileSystemException {
        // Fallback when rename cannot directly replace an existing file
        if (await target.exists()) {
          await target.delete();
        }
        await tmpFile.rename(target.path);
      }
    } catch (_) {
      try {
        if (await tmpFile.exists()) {
          await tmpFile.delete();
        }
      } catch (_) {}
      rethrow;
    }
  }

  Future<Set<String>> _collectExistingFilenames(
    Directory dir, {
    String? excludingDocFilename,
    Iterable<String>? reservedFilenames,
  }) async {
    final taken = <String>{};
    if (reservedFilenames != null) {
      for (final name in reservedFilenames) {
        final trimmed = name.trim();
        if (trimmed.isNotEmpty) taken.add(trimmed);
      }
    }
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.isNotEmpty
            ? entity.uri.pathSegments.last
            : entity.path.split(Platform.pathSeparator).last;
        if (name.isEmpty ||
            name.startsWith('.') ||
            name.toLowerCase().startsWith('vault_index')) {
          continue;
        }
        taken.add(name);
      }
    } catch (_) {
      // Fall back to reserved filenames if listing is restricted
    }
    if (excludingDocFilename != null && excludingDocFilename.isNotEmpty) {
      taken.removeWhere(
        (n) => n.toLowerCase() == excludingDocFilename.toLowerCase(),
      );
    }
    return taken;
  }

  Future<File?> _safeFileInVault(Directory dir, String filename) async {
    final cleaned = sanitizeFilename(
      filename.contains('.') ? stripMarkdownExtension(filename) : filename,
      fallback: 'untitled',
      stripAnyMarkdownExtension: true,
    );
    final ext = extractMarkdownExtension(filename) ?? '.md';
    final candidateName = '$cleaned$ext';
    final fullPath = '${dir.path}${Platform.pathSeparator}$candidateName';
    if (!isPathWithinDirectory(fullPath, dir.path)) return null;
    return File(fullPath);
  }

  /// Loads active notes, deletion tombstones, and active tab ID from
  /// `vault_index.json` + individual `.md` files on disk.
  ///
  /// Handles one-time migration from legacy `SharedPreferences` JSON dumps and
  /// recovers orphaned `.md` files if `vault_index.json` is corrupted.
  Future<VaultLoadResult> loadVault() async {
    final dir = await _resolveWritableDirectory();
    if (dir == null) {
      return _loadFromLegacyPrefs(migrateToDisk: false);
    }

    final indexFile =
        File('${dir.path}${Platform.pathSeparator}$indexFilename');
    if (!await indexFile.exists()) {
      final legacy = await _loadFromLegacyPrefs(migrateToDisk: true);
      if (legacy.documents.isNotEmpty || legacy.tombstones.isNotEmpty) {
        return legacy;
      }
      // Check for pre-existing .md files inside the vault folder
      final recovered = await _recoverMarkdownFiles(dir, existingIds: const {});
      if (recovered.isNotEmpty) {
        await saveVaultIndex(recovered, activeDocId: recovered.first.id);
        return VaultLoadResult(
          documents: recovered,
          activeDocId: recovered.first.id,
        );
      }
      return const VaultLoadResult(documents: []);
    }

    try {
      final raw = await indexFile.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('vault_index.json root is not an object');
      }

      final activeDocId = decoded['activeDocId'] as String?;
      final rawDocs = decoded['documents'];
      if (rawDocs is! List<dynamic>) {
        throw const FormatException('vault_index.json missing documents list');
      }

      final activeDocs = <InkDocument>[];
      final tombstones = <InkDocument>[];
      final seenFilenames = <String>{};
      final seenIds = <String>{};
      var recoveredPartial = false;

      for (final entry in rawDocs) {
        if (entry is! Map<String, dynamic>) {
          recoveredPartial = true;
          continue;
        }
        final id = entry['id'];
        if (id is! String || id.isEmpty) {
          recoveredPartial = true;
          continue;
        }
        seenIds.add(id);

        final isDeleted = entry['deletedAt'] is String &&
            (entry['deletedAt'] as String).isNotEmpty;
        if (isDeleted) {
          tombstones.add(InkDocument.fromIndexJson(entry, content: ''));
          continue;
        }

        final storedName = entry['storageFilename'] as String?;
        var content = (entry['content'] as String?) ?? '';
        String? resolvedFilename = storedName;

        if (storedName != null && storedName.trim().isNotEmpty) {
          final targetFile = await _safeFileInVault(dir, storedName);
          if (targetFile != null && await targetFile.exists()) {
            try {
              final bytes = await targetFile.readAsBytes();
              content = utf8.decode(bytes, allowMalformed: true);
              resolvedFilename =
                  targetFile.path.split(Platform.pathSeparator).last;
              seenFilenames.add(resolvedFilename.toLowerCase());
            } catch (_) {
              recoveredPartial = true;
            }
          } else {
            recoveredPartial = true;
          }
        }

        activeDocs.add(
          InkDocument.fromIndexJson(entry, content: content).copyWith(
            storageFilename: resolvedFilename,
          ),
        );
      }

      // Recover any untracked markdown files dropped into the vault folder
      final orphans = await _recoverMarkdownFiles(
        dir,
        existingIds: seenIds,
        existingFilenames: seenFilenames,
      );
      activeDocs.addAll(orphans);

      final resolvedActive =
          activeDocId != null && activeDocs.any((d) => d.id == activeDocId)
              ? activeDocId
              : (activeDocs.isNotEmpty ? activeDocs.first.id : null);

      return VaultLoadResult(
        documents: activeDocs,
        tombstones: tombstones,
        activeDocId: resolvedActive,
        recoveredFromCorruption: recoveredPartial,
        warning: recoveredPartial
            ? 'Some vault index entries were skipped or missing their .md file.'
            : null,
      );
    } catch (e) {
      // Back up corrupt index before recovering notes from disk
      try {
        final stamp =
            DateTime.now().toUtc().toIso8601String().replaceAll(':', '-');
        final backup = File(
            '${dir.path}${Platform.pathSeparator}vault_index.corrupt.$stamp.json');
        await indexFile.rename(backup.path);
      } catch (_) {}

      final recovered = await _recoverMarkdownFiles(dir, existingIds: const {});
      if (recovered.isNotEmpty) {
        try {
          await saveVaultIndex(recovered, activeDocId: recovered.first.id);
        } catch (_) {}
      }
      return VaultLoadResult(
        documents: recovered,
        activeDocId: recovered.isNotEmpty ? recovered.first.id : null,
        recoveredFromCorruption: true,
        warning: 'Vault index was corrupted and rebuilt from disk files: $e',
      );
    }
  }

  Future<VaultLoadResult> _loadFromLegacyPrefs({
    required bool migrateToDisk,
  }) async {
    String? raw;
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      raw = prefs.getString(legacyVaultPrefsKey);
    } catch (_) {
      return const VaultLoadResult(documents: []);
    }
    if (raw == null || raw.isEmpty) {
      return const VaultLoadResult(documents: []);
    }

    final parsed = <InkDocument>[];
    var hadCorruptEntry = false;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List<dynamic>) {
        for (final item in decoded) {
          if (item is! Map<String, dynamic>) {
            hadCorruptEntry = true;
            continue;
          }
          try {
            parsed.add(InkDocument.fromJson(item));
          } catch (_) {
            hadCorruptEntry = true;
          }
        }
      }
    } catch (e) {
      return VaultLoadResult(
        documents: const [],
        recoveredFromCorruption: true,
        warning: 'Legacy vault preferences could not be decoded: $e',
      );
    }

    if (!migrateToDisk || parsed.isEmpty) {
      return VaultLoadResult(
        documents: parsed,
        activeDocId: parsed.isNotEmpty ? parsed.first.id : null,
        recoveredFromCorruption: hadCorruptEntry,
      );
    }

    final migrated = <InkDocument>[];
    final reserved = <String>[];
    var allSaved = true;
    for (final doc in parsed) {
      final res = await saveDocumentFile(
        doc,
        reservedFilenames: reserved,
      );
      migrated.add(res.document);
      if (res.document.storageFilename != null) {
        reserved.add(res.document.storageFilename!);
      }
      if (!res.ok) {
        allSaved = false;
      }
    }

    var indexSaved = false;
    if (allSaved) {
      indexSaved = await saveVaultIndex(
        migrated,
        activeDocId: migrated.isNotEmpty ? migrated.first.id : null,
      );
    }
    if (allSaved && indexSaved) {
      // Remove heavy legacy JSON blob only after verified disk migration
      try {
        await prefs.remove(legacyVaultPrefsKey);
      } catch (_) {}
    }

    return VaultLoadResult(
      documents: migrated,
      activeDocId: migrated.isNotEmpty ? migrated.first.id : null,
      recoveredFromCorruption: hadCorruptEntry,
      migratedFromLegacyPrefs: allSaved && indexSaved,
      warning: (!allSaved || !indexSaved)
          ? 'Vault migration partially failed; legacy backup kept.'
          : null,
    );
  }

  Future<List<InkDocument>> _recoverMarkdownFiles(
    Directory dir, {
    required Set<String> existingIds,
    Set<String> existingFilenames = const {},
  }) async {
    final recovered = <InkDocument>[];
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final filename = entity.path.split(Platform.pathSeparator).last;
        if (filename.startsWith('.') ||
            filename.toLowerCase().startsWith('vault_index')) {
          continue;
        }
        if (!hasSupportedMarkdownExtension(filename)) continue;
        if (existingFilenames.contains(filename.toLowerCase())) continue;

        try {
          final stat = await entity.stat();
          if (stat.size > defaultMaxReadBytes) continue;
          final bytes = await entity.readAsBytes();
          if (bytes.contains(0)) continue;
          final content = utf8.decode(bytes, allowMalformed: true);
          var id =
              'disk-${InkDocument.computeContentHash(filename).substring(0, 12)}';
          while (existingIds.contains(id) || recovered.any((d) => d.id == id)) {
            id = 'disk-${DateTime.now().microsecondsSinceEpoch}';
          }
          recovered.add(
            InkDocument(
              id: id,
              title: stripMarkdownExtension(filename),
              content: content,
              createdAt: stat.modified.toUtc(),
              updatedAt: stat.modified.toUtc(),
              storageFilename: filename,
            ),
          );
        } catch (_) {
          // Skip unreadable files during recovery
        }
      }
    } catch (_) {}
    return recovered;
  }

  /// Atomically writes lightweight metadata-only `vault_index.json` (never embeds note bodies).
  Future<bool> saveVaultIndex(
    List<InkDocument> allDocuments, {
    String? activeDocId,
  }) async {
    final dir = await _resolveWritableDirectory();
    if (dir == null) {
      return !enableDiskIo || kIsWeb;
    }
    try {
      final indexFile =
          File('${dir.path}${Platform.pathSeparator}$indexFilename');
      final payload = <String, dynamic>{
        'schemaVersion': indexSchemaVersion,
        if (activeDocId != null) 'activeDocId': activeDocId,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
        'documents': allDocuments.map((d) => d.toIndexJson()).toList(),
      };
      await _writeFileAtomic(indexFile, jsonEncode(payload));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Atomically writes [doc] to disk keyed by its unique [InkDocument.storageFilename].
  ///
  /// For first manual saves of `untitled` notes or explicit renames, pass
  /// [explicitTitle] and/or [explicitFilename]. Old files are deleted ONLY
  /// after the new file writes cleanly (preventing both data loss and orphan files).
  Future<VaultSaveResult> saveDocumentFile(
    InkDocument doc, {
    String? explicitTitle,
    String? explicitFilename,
    Iterable<String>? reservedFilenames,
    List<InkDocument>? allDocuments,
    String? activeDocId,
  }) async {
    final nextTitle = (explicitTitle != null && explicitTitle.trim().isNotEmpty)
        ? explicitTitle.trim()
        : doc.title;
    var updatedDoc = doc.copyWith(title: nextTitle);

    final dir = await _resolveWritableDirectory();
    if (dir == null) {
      final fallbackName = _computeDesiredFilename(
        updatedDoc,
        explicitFilename: explicitFilename,
        explicitTitle: explicitTitle,
        takenFilenames: reservedFilenames ?? const [],
      );
      updatedDoc = updatedDoc.copyWith(storageFilename: fallbackName);
      if (kIsWeb || !enableDiskIo) {
        return VaultSaveResult(
          ok: true,
          document: updatedDoc,
          externalWriteOk: true,
        );
      }
      return VaultSaveResult(
        ok: false,
        document: updatedDoc,
        externalWriteOk: false,
        error: 'Vault directory is unavailable or not writable.',
      );
    }

    final oldFilename = doc.storageFilename?.trim();
    final oldFullPath = (oldFilename != null && oldFilename.isNotEmpty)
        ? '${dir.path}${Platform.pathSeparator}$oldFilename'
        : null;

    final wantsRename =
        (explicitFilename != null && explicitFilename.trim().isNotEmpty) ||
            (explicitTitle != null && explicitTitle.trim().isNotEmpty);

    final taken = await _collectExistingFilenames(
      dir,
      excludingDocFilename: oldFilename,
      reservedFilenames: reservedFilenames,
    );

    final String nextFilename;
    if (!wantsRename && oldFilename != null && oldFilename.isNotEmpty) {
      final ext = extractMarkdownExtension(oldFilename) ?? '.md';
      final base = stripMarkdownExtension(oldFilename);
      nextFilename =
          '${sanitizeFilename(base, fallback: 'untitled', stripAnyMarkdownExtension: true)}$ext';
    } else {
      nextFilename = _computeDesiredFilename(
        updatedDoc,
        explicitFilename: explicitFilename,
        explicitTitle: explicitTitle,
        takenFilenames: taken,
      );
    }

    final targetPath = '${dir.path}${Platform.pathSeparator}$nextFilename';
    if (!isPathWithinDirectory(targetPath, dir.path)) {
      return VaultSaveResult(
        ok: false,
        document: updatedDoc,
        externalWriteOk: false,
        error: 'Refused to write outside the vault directory.',
      );
    }

    // Update externalPath if it previously pointed to the old vault file
    var nextExternalPath = doc.externalPath;
    final externalWasInsideOldVault = oldFullPath != null &&
        doc.externalPath != null &&
        doc.externalPath!.trim().isNotEmpty &&
        isPathWithinDirectory(doc.externalPath!, dir.path) &&
        doc.externalPath!.toLowerCase() == oldFullPath.toLowerCase();
    if (externalWasInsideOldVault) {
      nextExternalPath = targetPath;
    }

    updatedDoc = updatedDoc.copyWith(
      storageFilename: nextFilename,
      externalPath: nextExternalPath,
    );

    var externalWriteOk = true;
    String? externalError;
    if (nextExternalPath != null &&
        nextExternalPath.trim().isNotEmpty &&
        !nextExternalPath.trim().startsWith('content://') &&
        !isPathWithinDirectory(nextExternalPath, dir.path)) {
      try {
        await _writeFileAtomic(File(nextExternalPath), updatedDoc.content);
      } catch (e) {
        externalWriteOk = false;
        externalError = 'External file write failed: $e';
      }
    }

    try {
      await _writeFileAtomic(File(targetPath), updatedDoc.content);

      // Remove old file on rename only AFTER the new file is safely written
      if (oldFilename != null &&
          oldFilename.isNotEmpty &&
          oldFilename.toLowerCase() != nextFilename.toLowerCase()) {
        final oldFile = await _safeFileInVault(dir, oldFilename);
        if (oldFile != null && await oldFile.exists()) {
          try {
            await oldFile.delete();
          } catch (_) {
            // Non-fatal; new file and index remain intact
          }
        }
      }

      if (allDocuments != null) {
        final replaced = allDocuments
            .map((d) => d.id == updatedDoc.id ? updatedDoc : d)
            .toList();
        if (!replaced.any((d) => d.id == updatedDoc.id)) {
          replaced.add(updatedDoc);
        }
        final indexOk =
            await saveVaultIndex(replaced, activeDocId: activeDocId);
        if (!indexOk) {
          return VaultSaveResult(
            ok: false,
            document: updatedDoc,
            externalWriteOk: externalWriteOk,
            writtenPath: targetPath,
            error: 'Note saved, but failed to update vault_index.json.',
          );
        }
      }

      return VaultSaveResult(
        ok: externalWriteOk,
        document: updatedDoc,
        externalWriteOk: externalWriteOk,
        writtenPath: targetPath,
        error: externalError,
      );
    } catch (e) {
      return VaultSaveResult(
        ok: false,
        document: updatedDoc,
        externalWriteOk: externalWriteOk,
        error: 'Failed to save "$nextFilename": $e',
      );
    }
  }

  String _computeDesiredFilename(
    InkDocument doc, {
    String? explicitFilename,
    String? explicitTitle,
    required Iterable<String> takenFilenames,
  }) {
    final raw = (explicitFilename != null && explicitFilename.trim().isNotEmpty)
        ? explicitFilename.trim()
        : (explicitTitle != null && explicitTitle.trim().isNotEmpty)
            ? explicitTitle.trim()
            : doc.title.trim();
    final ext = extractMarkdownExtension(raw) ?? '.md';
    final base = raw.isEmpty ? 'untitled' : raw;
    return resolveCollisionSafeFilename(base, takenFilenames, extension: ext);
  }

  /// Deletes [doc]'s canonical `.md` file keyed strictly by [InkDocument.storageFilename].
  ///
  /// Never deletes by sanitized title when [storageFilename] is missing unless
  /// falling back to the unique `effectiveStorageFilename` (`<doc.id>.md`).
  Future<bool> deleteDocumentFile(InkDocument doc) async {
    final dir = await _resolveWritableDirectory();
    if (dir == null) {
      return !enableDiskIo || kIsWeb;
    }
    try {
      final target = await _safeFileInVault(dir, doc.effectiveStorageFilename);
      if (target == null) return false;
      if (await target.exists()) {
        await target.delete();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Deletes the note's disk file and returns a tombstone preserving `driveFileId`
  /// so Google Drive sync trashes the remote note instead of resurrecting it.
  Future<InkDocument> softDeleteDocument(InkDocument doc) async {
    await deleteDocumentFile(doc);
    return doc.copyWith(
      content: '',
      deletedAt: DateTime.now().toUtc(),
      pendingDriveSync: doc.driveFileId != null,
      clearExternalPath: true,
    );
  }

  /// Drops tombstones that no longer require Drive sync deletion or expired past [retention].
  List<InkDocument> purgeSyncedTombstones(
    List<InkDocument> docs, {
    Duration retention = const Duration(days: 30),
  }) {
    final cutoff = DateTime.now().toUtc().subtract(retention);
    return docs.where((doc) {
      if (!doc.isDeleted) return true;
      if (doc.pendingDriveSync && doc.driveFileId != null) return true;
      return doc.deletedAt != null && doc.deletedAt!.isAfter(cutoff);
    }).toList();
  }

  /// Saves all active documents with collision-safe filenames and updates `vault_index.json`.
  Future<List<InkDocument>> syncDocumentsToDisk(
    List<InkDocument> docs, {
    String? activeDocId,
  }) async {
    final updated = <InkDocument>[];
    final reserved = <String>[];

    for (final doc in docs) {
      if (doc.isDeleted) {
        updated.add(doc);
        continue;
      }
      final result = await saveDocumentFile(
        doc,
        reservedFilenames: reserved,
      );
      updated.add(result.document);
      if (result.document.storageFilename != null) {
        reserved.add(result.document.storageFilename!);
      }
    }

    await saveVaultIndex(updated, activeDocId: activeDocId);
    return updated;
  }

  /// Async safe reader for external `.md`/`.txt` files (off the UI thread blocking calls).
  ///
  /// Enforces supported extension, [maxBytes] cap (5 MB default), and rejects binary NUL bytes.
  Future<InkDocument?> readExternalDocumentAsync(
    String rawPath, {
    int maxBytes = defaultMaxReadBytes,
  }) async {
    if (kIsWeb) return null;
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty) return null;
    final file = File(trimmed);
    if (!hasSupportedMarkdownExtension(file.path)) return null;
    if (!await file.exists()) return null;

    final stat = await file.stat();
    if (stat.type != FileSystemEntityType.file || stat.size > maxBytes) {
      return null;
    }

    final bytes = await file.readAsBytes();
    if (bytes.contains(0)) return null;
    final content = utf8.decode(bytes, allowMalformed: true);
    final rawName = file.path.split(Platform.pathSeparator).last;
    final title = sanitizeFilename(
      rawName,
      fallback: 'untitled',
      stripAnyMarkdownExtension: true,
    );
    return InkDocument(
      id: 'ext-${InkDocument.computeContentHash(file.path).substring(0, 16)}',
      title: title,
      content: content,
      createdAt: stat.modified.toUtc(),
      updatedAt: stat.modified.toUtc(),
      externalPath: file.path,
    );
  }
}
