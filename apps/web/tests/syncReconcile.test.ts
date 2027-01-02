import { describe, it, expect } from 'vitest';
import { reconcileDocuments, type DriveFileMeta } from '../src/features/sync/googleDriveSync';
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
});
