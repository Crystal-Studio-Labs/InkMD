import { describe, it, expect } from 'vitest';
import {
  computeMd5Hex,
  reconcileDocuments,
  type DriveFileMeta,
} from '../src/features/sync/googleDriveSync';
import { computeContentHash, type InkDocument } from '../src/features/vault/localStore';

function makeDoc(overrides: Partial<InkDocument> = {}): InkDocument {
  const content = overrides.content ?? '# Hello';
  return {
    id: 'doc-1',
    title: 'notes',
    content,
    createdAt: '2026-12-01T00:00:00.000Z',
    updatedAt: '2026-12-01T10:00:00.000Z',
    ...overrides,
  };
}

describe('reconcileDocuments (two-way Google Drive sync)', () => {
  it('uploads new local docs missing on Drive', () => {
    const ops = reconcileDocuments([makeDoc()], []);
    expect(ops).toHaveLength(1);
    expect(ops[0]?.type).toBe('upload-new');
  });

  it('downloads remote-only markdown files', () => {
    const remote: DriveFileMeta = {
      id: 'drive-1',
      name: 'remote-note.md',
      modifiedTime: '2026-12-02T00:00:00.000Z',
    };
    const ops = reconcileDocuments([], [remote]);
    expect(ops).toHaveLength(1);
    expect(ops[0]?.type).toBe('download-new');
  });

  it('pushes when local changed after last sync and remote did not', () => {
    const doc = makeDoc({
      driveFileId: 'drive-1',
      lastSyncedAt: '2026-12-01T10:00:00.000Z',
      syncedHash: computeContentHash('# Old'),
      content: '# Updated locally',
      updatedAt: '2026-12-01T12:00:00.000Z',
    });
    const remote: DriveFileMeta = {
      id: 'drive-1',
      name: 'notes.md',
      modifiedTime: '2026-12-01T10:00:00.000Z',
    };
    const ops = reconcileDocuments([doc], [remote]);
    expect(ops[0]?.type).toBe('upload-update');
  });

  it('pulls when remote changed after last sync and local did not', () => {
    const content = '# Synced base';
    const doc = makeDoc({
      driveFileId: 'drive-1',
      lastSyncedAt: '2026-12-01T10:00:00.000Z',
      syncedHash: computeContentHash(content),
      content,
      updatedAt: '2026-12-01T10:00:00.000Z',
    });
    const remote: DriveFileMeta = {
      id: 'drive-1',
      name: 'notes.md',
      modifiedTime: '2026-12-01T15:00:00.000Z',
    };
    const ops = reconcileDocuments([doc], [remote]);
    expect(ops[0]?.type).toBe('download-update');
  });

  it('creates a conflict copy when both local and remote edited independently', () => {
    const doc = makeDoc({
      driveFileId: 'drive-1',
      lastSyncedAt: '2026-12-01T10:00:00.000Z',
      syncedHash: computeContentHash('# Original'),
      content: '# Local edit',
      updatedAt: '2026-12-01T12:00:00.000Z',
    });
    const remote: DriveFileMeta = {
      id: 'drive-1',
      name: 'notes.md',
      modifiedTime: '2026-12-01T13:00:00.000Z',
    };
    const ops = reconcileDocuments([doc], [remote]);
    expect(ops[0]?.type).toBe('conflict-keep-both');
  });

  it('push-only mode never emits download-new or download-update operations', () => {
    const cleanContent = '# Clean base';
    const cleanDoc = makeDoc({
      id: 'clean-1',
      title: 'clean',
      driveFileId: 'drive-clean',
      lastSyncedAt: '2026-12-01T10:00:00.000Z',
      syncedHash: computeContentHash(cleanContent),
      content: cleanContent,
      updatedAt: '2026-12-01T10:00:00.000Z',
    });
    const dirtyDoc = makeDoc({
      id: 'dirty-1',
      title: 'dirty',
      driveFileId: 'drive-dirty',
      lastSyncedAt: '2026-12-01T10:00:00.000Z',
      syncedHash: computeContentHash('# Old'),
      content: '# New local edit',
      updatedAt: '2026-12-01T12:00:00.000Z',
    });
    const remotes: DriveFileMeta[] = [
      {
        id: 'drive-clean',
        name: 'clean.md',
        modifiedTime: '2026-12-02T10:00:00.000Z',
      },
      {
        id: 'drive-dirty',
        name: 'dirty.md',
        modifiedTime: '2026-12-01T10:00:00.000Z',
      },
      {
        id: 'drive-other',
        name: 'other-device.md',
        modifiedTime: '2026-12-02T15:00:00.000Z',
      },
    ];

    const ops = reconcileDocuments([cleanDoc, dirtyDoc], remotes, { mode: 'push-only' });
    expect(ops.some((o) => o.type === 'download-new' || o.type === 'download-update')).toBe(false);
    expect(ops).toHaveLength(1);
    expect(ops[0]?.type).toBe('upload-update');
  });

  it('deduplicates unlinked same-name files with identical md5Checksum as noop', () => {
    const content = '# Same content from two devices';
    const doc = makeDoc({
      content,
      updatedAt: '2026-12-02T10:00:00.000Z',
      lastSyncedAt: undefined,
    });
    const remote: DriveFileMeta = {
      id: 'drive-same',
      name: 'notes.md',
      modifiedTime: '2026-12-01T10:00:00.000Z',
      md5Checksum: computeMd5Hex(content),
    };
    const ops = reconcileDocuments([doc], [remote]);
    expect(ops).toHaveLength(1);
    expect(ops[0]?.type).toBe('noop');
    if (ops[0]?.type === 'noop') {
      expect(ops[0].localDoc.driveFileId).toBe('drive-same');
      expect(ops[0].localDoc.lastSyncedAt).toBe(remote.modifiedTime);
      expect(ops[0].localDoc.syncedHash).toBe(computeContentHash(content));
    }
  });
});
