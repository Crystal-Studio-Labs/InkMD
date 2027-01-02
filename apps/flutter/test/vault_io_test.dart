import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:inkmd_flutter/core/filename_utils.dart';
import 'package:inkmd_flutter/features/vault/ink_document.dart';
import 'package:inkmd_flutter/features/vault/local_vault_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tempDir;
  late LocalVaultService vault;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('inkmd_vault_io_test_');
    vault = LocalVaultService(
      enableDiskIo: true,
      overrideDirectoryPath: tempDir.path,
    );
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test(
      'create, save, rename, collision safety, and soft delete persist cleanly',
      () async {
    final now = DateTime.utc(2026, 12, 17, 10);
    final doc1 = InkDocument(
      id: 'doc-1',
      title: 'alpha',
      content: '# Alpha\n\nFirst draft.',
      createdAt: now,
      updatedAt: now,
    );
    final save1 = await vault.saveDocumentFile(
      doc1,
      explicitTitle: 'alpha',
      explicitFilename: 'alpha.md',
      allDocuments: [doc1],
      activeDocId: doc1.id,
    );
    expect(save1.ok, isTrue);
    expect(File('${tempDir.path}/alpha.md').existsSync(), isTrue);

    // Collision-safe second doc with same title
    final doc2 = InkDocument(
      id: 'doc-2',
      title: 'alpha',
      content: '# Alpha Copy\n\nSecond draft.',
      createdAt: now,
      updatedAt: now,
    );
    final uniqueName = resolveCollisionSafeFilename(
      'alpha',
      [save1.document.effectiveStorageFilename],
    );
    expect(uniqueName, isNot('alpha.md'));
    final save2 = await vault.saveDocumentFile(
      doc2,
      explicitTitle: 'alpha',
      explicitFilename: uniqueName,
      reservedFilenames: [save1.document.effectiveStorageFilename],
      allDocuments: [save1.document, doc2],
      activeDocId: doc2.id,
    );
    expect(save2.ok, isTrue);
    expect(File('${tempDir.path}/$uniqueName').existsSync(), isTrue);

    // Reload vault from disk
    final loaded = await vault.loadVault();
    expect(loaded.documents, hasLength(2));
    expect(loaded.activeDocId, 'doc-2');

    // Rename doc1 without leaving orphan files
    final renamed = save1.document.copyWith(title: 'beta', updatedAt: now);
    final renameRes = await vault.saveDocumentFile(
      renamed,
      explicitTitle: 'beta',
      explicitFilename: 'beta.md',
      allDocuments: [renamed, save2.document],
      activeDocId: renamed.id,
    );
    expect(renameRes.ok, isTrue);
    expect(File('${tempDir.path}/beta.md').existsSync(), isTrue);
    expect(File('${tempDir.path}/alpha.md').existsSync(), isFalse);

    // Soft-delete synced doc yields tombstone with pendingDriveSync = true
    final linked = renameRes.document.copyWith(driveFileId: 'drive-abc');
    final tombstone = await vault.softDeleteDocument(linked);
    expect(tombstone.isDeleted, isTrue);
    expect(tombstone.pendingDriveSync, isTrue);
    expect(File('${tempDir.path}/beta.md').existsSync(), isFalse);
  });

  test('recovers markdown files when vault_index.json is corrupted', () async {
    await File('${tempDir.path}/recovered.md')
        .writeAsString('# Recovered Note\n\nStill safe!');
    await File('${tempDir.path}/${LocalVaultService.indexFilename}')
        .writeAsString('{broken-json');

    final loaded = await vault.loadVault();
    expect(loaded.recoveredFromCorruption, isTrue);
    expect(loaded.documents, hasLength(1));
    expect(loaded.documents.single.title, 'recovered');
    expect(loaded.documents.single.content, contains('Still safe!'));
  });

  test('handles CRLF line endings and 2 MB markdown documents cleanly',
      () async {
    final now = DateTime.utc(2026, 12, 17, 12);
    final chunk = 'Line with **bold** and CRLF.\r\n';
    final twoMbContent = chunk * ((2 * 1024 * 1024) ~/ chunk.length);
    final bigDoc = InkDocument(
      id: 'doc-big',
      title: 'large-note',
      content: twoMbContent,
      createdAt: now,
      updatedAt: now,
    );

    final saveRes = await vault.saveDocumentFile(
      bigDoc,
      allDocuments: [bigDoc],
      activeDocId: bigDoc.id,
    );
    expect(saveRes.ok, isTrue);

    final loaded = await vault.loadVault();
    expect(loaded.documents.single.content.length, twoMbContent.length);
  });

  test('migrates legacy inkmd_flutter_vault_v1 SharedPreferences payload once',
      () async {
    final now = DateTime.utc(2026, 12, 1);
    SharedPreferences.setMockInitialValues({
      LocalVaultService.legacyVaultPrefsKey: jsonEncode([
        InkDocument(
          id: 'legacy-1',
          title: 'migrated-note',
          content: '# Migrated\n\nFrom legacy prefs.',
          createdAt: now,
          updatedAt: now,
        ).toJson(),
      ]),
    });

    final loaded = await vault.loadVault();
    expect(loaded.migratedFromLegacyPrefs, isTrue);
    expect(loaded.documents.single.title, 'migrated-note');
    expect(loaded.documents.single.content, contains('From legacy prefs.'));
  });
}
