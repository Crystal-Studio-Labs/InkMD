// @vitest-environment jsdom
import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import {
  clearDriveToken,
  formatConflictTimestamp,
  getPendingDriveSync,
  getStoredDriveAccount,
  listRemoteFiles,
  mergeSyncResults,
  reconcileDocuments,
  saveDriveAccountMeta,
  setPendingDriveSync,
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

describe('Google Drive sync edge cases', () => {
  const originalFetch = globalThis.fetch;

  beforeEach(() => {
    localStorage.clear();
    sessionStorage.clear();
  });

  afterEach(() => {
    globalThis.fetch = originalFetch;
    vi.restoreAllMocks();
  });

  it('creates conflict-keep-both on unlinked same-name first sync when timestamps differ', () => {
    const doc = makeDoc({
      updatedAt: '2026-12-02T10:00:00.000Z',
      lastSyncedAt: undefined,
    });
    const remote: DriveFileMeta = {
      id: 'drive-1',
      name: 'notes.md',
      modifiedTime: '2026-12-01T10:00:00.000Z',
    };
    const ops = reconcileDocuments([doc], [remote]);
    expect(ops[0]?.type).toBe('conflict-keep-both');
  });

  it('emits delete-remote for deletion tombstones instead of resurrecting deleted notes', () => {
    const tombstone = makeDoc({
      driveFileId: 'drive-del',
      deletedAt: '2026-12-03T00:00:00.000Z',
    });
    const remote: DriveFileMeta = {
      id: 'drive-del',
      name: 'notes.md',
      modifiedTime: '2026-12-02T00:00:00.000Z',
    };
    const ops = reconcileDocuments([tombstone], [remote]);
    expect(ops).toHaveLength(1);
    expect(ops[0]?.type).toBe('delete-remote');
  });

  it('pulls .markdown, .mkd, .mdx, and .txt files from Drive', () => {
    const remotes: DriveFileMeta[] = [
      { id: '1', name: 'a.md', modifiedTime: '2026-12-01T00:00:00.000Z' },
      { id: '2', name: 'b.markdown', modifiedTime: '2026-12-01T00:00:00.000Z' },
      { id: '3', name: 'c.mkd', modifiedTime: '2026-12-01T00:00:00.000Z' },
      { id: '4', name: 'd.mdx', modifiedTime: '2026-12-01T00:00:00.000Z' },
      { id: '5', name: 'e.txt', modifiedTime: '2026-12-01T00:00:00.000Z' },
      { id: '6', name: 'ignore.png', modifiedTime: '2026-12-01T00:00:00.000Z' },
    ];
    const ops = reconcileDocuments([], remotes);
    expect(ops.filter((o) => o.type === 'download-new')).toHaveLength(5);
  });

  it('formats conflict timestamps with second precision', () => {
    const stamp = formatConflictTimestamp(new Date('2027-01-01T14:25:39.000Z'));
    expect(stamp).toBe('2027-01-01 14-25-39');
  });

  it('preserves mid-sync edits and newly created local docs in mergeSyncResults', () => {
    const snap = [makeDoc({ id: 'a', content: 'v1' })];
    const current = [
      makeDoc({ id: 'a', content: 'v2-typed-mid-sync' }),
      makeDoc({ id: 'new-local', title: 'scratch', content: 'new' }),
    ];
    const synced = [
      makeDoc({
        id: 'a',
        content: 'v1',
        driveFileId: 'drive-a',
        lastSyncedAt: '2027-01-01T00:00:00.000Z',
        syncedHash: computeContentHash('v1'),
      }),
      makeDoc({ id: 'remote-new', title: 'pulled', content: 'remote' }),
    ];

    const merged = mergeSyncResults(current, snap, synced);
    const a = merged.find((d) => d.id === 'a');
    expect(a?.content).toBe('v2-typed-mid-sync');
    expect(a?.driveFileId).toBe('drive-a');
    expect(merged.some((d) => d.id === 'new-local')).toBe(true);
    expect(merged.some((d) => d.id === 'remote-new')).toBe(true);
  });

  it('paginates Drive file listings via nextPageToken and handles HTTP 401 cleanly', async () => {
    const fetchMock = vi
      .fn()
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({
          files: [{ id: '1', name: 'p1.md', modifiedTime: '2027-01-01T00:00:00Z' }],
          nextPageToken: 'page-2',
        }),
      })
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({
          files: [{ id: '2', name: 'p2.md', modifiedTime: '2027-01-01T00:00:00Z' }],
        }),
      });
    globalThis.fetch = fetchMock as unknown as typeof fetch;

    const files = await listRemoteFiles('tok', 'folder-id');
    expect(files).toHaveLength(2);
    expect(fetchMock).toHaveBeenCalledTimes(2);
    expect(String(fetchMock.mock.calls[1]?.[0])).toContain('pageToken=page-2');

    // Now test 401 handling keeps account metadata for silent renewal
    saveDriveAccountMeta({ connected: true, email: 'user@example.com' });
    globalThis.fetch = vi.fn().mockResolvedValueOnce({ ok: false, status: 401 }) as unknown as typeof fetch;
    await expect(listRemoteFiles('expired-tok', 'folder-id')).rejects.toThrow('AUTH_EXPIRED');
    expect(getStoredDriveAccount().email).toBe('user@example.com');
    expect(getStoredDriveAccount().connected).toBe(true);

    clearDriveToken(true);
    expect(getStoredDriveAccount().connected).toBe(false);
  });

  it('persists offline pending sync queue flag', () => {
    expect(getPendingDriveSync()).toBe(false);
    setPendingDriveSync(true);
    expect(getPendingDriveSync()).toBe(true);
    setPendingDriveSync(false);
    expect(getPendingDriveSync()).toBe(false);
  });
});
