import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../sync/google_drive_sync.dart';
import 'ink_document.dart';

class LocalVaultService {
  static const _customDirKey = 'inkmd_offline_vault_dir';
  final bool enableDiskIo;

  const LocalVaultService({this.enableDiskIo = true});

  Future<String?> getWorkspaceDirectoryPath() async {
    if (kIsWeb) return 'IndexedDB Offline Storage';
    if (!enableDiskIo) return 'Memory Vault (Test)';
    final prefs = await SharedPreferences.getInstance();
    final custom = prefs.getString(_customDirKey);
    if (custom != null && custom.isNotEmpty) {
      return custom;
    }
    try {
      final appDocs = await getApplicationDocumentsDirectory();
      return '${appDocs.path}${Platform.pathSeparator}InkMD';
    } catch (_) {
      return null;
    }
  }

  Future<bool> hasCustomWorkspaceFolder() async {
    final prefs = await SharedPreferences.getInstance();
    final custom = prefs.getString(_customDirKey);
    return custom != null && custom.isNotEmpty;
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
      final probe = File('$selected${Platform.pathSeparator}.inkmd_write_check');
      await probe.writeAsString('ok');
      await probe.delete();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_customDirKey, selected);
      return selected;
    } catch (_) {
      return null;
    }
  }

  Future<void> clearCustomWorkspaceDirectory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_customDirKey);
  }

  Future<Directory?> _resolveWritableDirectory() async {
    if (kIsWeb || !enableDiskIo) return null;
    final path = await getWorkspaceDirectoryPath();
    if (path == null) return null;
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

  Future<void> saveDocumentFile(InkDocument doc) async {
    if (!kIsWeb && enableDiskIo && doc.externalPath != null && doc.externalPath!.trim().isNotEmpty) {
      try {
        await File(doc.externalPath!).writeAsString(doc.content);
      } catch (_) {
        // Ignore if original path became read-only or unavailable
      }
    }
    final dir = await _resolveWritableDirectory();
    if (dir == null) return;
    try {
      final safeName = sanitizeDriveFilename(doc.title);
      final file = File('${dir.path}${Platform.pathSeparator}$safeName.md');
      await file.writeAsString(doc.content);
    } catch (_) {
      // SharedPreferences remains primary fallback if scoped storage restricts raw writes
    }
  }

  Future<void> deleteDocumentFile(InkDocument doc) async {
    final dir = await _resolveWritableDirectory();
    if (dir == null) return;
    try {
      final safeName = sanitizeDriveFilename(doc.title);
      final file = File('${dir.path}${Platform.pathSeparator}$safeName.md');
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Ignore deletion errors on restricted directories
    }
  }

  Future<void> syncDocumentsToDisk(List<InkDocument> docs) async {
    for (final doc in docs) {
      await saveDocumentFile(doc);
    }
  }
}
