// @vitest-environment jsdom
import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import {
  checkRemoteNameExists,
  clearDriveToken,
  computeMd5Hex,
  formatConflictTimestamp,
  getPendingDriveSync,
  getStoredDriveAccount,
  listRemoteFiles,
  mergeSyncResults,
  mergeSyncResultsDetailed,
  reconcileDocuments,
  renameRemoteFile,
  runTwoWaySync,
  saveDriveAccountMeta,
  setPendingDriveSync,
  type DriveFileMeta,
  type SyncableInkDocument,
} from '../src/features/sync/googleDriveSync';
import { selectDriveSyncNotification } from '../src/core/notifications';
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

  it('computes RFC 1321 MD5 hex matching Google Drive md5Checksum vectors', () => {
    expect(computeMd5Hex('')).toBe('d41d8cd98f00b204e9800998ecf8427e');
    expect(computeMd5Hex('abc')).toBe('900150983cd24fb0d6963f7d28e17f72');
  });

  it('preserves prior syncedHash/lastSyncedAt and flags pendingDriveSync when edited mid-sync', () => {
    const oldHash = computeContentHash('v0');
    const snap: SyncableInkDocument[] = [
      makeDoc({
        id: 'a',
        content: 'v1',
        lastSyncedAt: '2026-12-01T09:00:00.000Z',
        syncedHash: oldHash,
      }),
      makeDoc({
        id: 'untouched',
        title: 'clean',
        content: 'stay-here',
      }),
    ];
    const current: SyncableInkDocument[] = [
      makeDoc({
        id: 'a',
        content: 'v2-typed-mid-sync',
        lastSyncedAt: '2026-12-01T09:00:00.000Z',
        syncedHash: oldHash,
      }),
      makeDoc({
        id: 'untouched',
        title: 'clean',
        content: 'stay-here',
      }),
    ];
    const synced: SyncableInkDocument[] = [
      makeDoc({
        id: 'a',
        content: 'v1',
        driveFileId: 'drive-a',
        lastSyncedAt: '2027-01-02T00:00:00.000Z',
        syncedHash: computeContentHash('v1'),
      }),
      makeDoc({
        id: 'pulled-doc',
        title: 'remote',
        content: 'from-phone',
      }),
    ];

    const detailed = mergeSyncResultsDetailed(current, snap, synced, {
      pulledDocIds: new Set(['a', 'pulled-doc']),
    });
    const a = detailed.mergedDocs.find((d) => d.id === 'a');
    expect(a?.content).toBe('v2-typed-mid-sync');
    expect(a?.driveFileId).toBe('drive-a');
    expect(a?.pendingDriveSync).toBe(true);
    expect(a?.lastSyncedAt).toBe('2026-12-01T09:00:00.000Z');
    expect(a?.syncedHash).toBe(oldHash);
    expect(detailed.hasMidSyncEdits).toBe(true);
    expect(detailed.safeToApplyActiveIds.has('a')).toBe(false);
    expect(detailed.safeToApplyActiveIds.has('pulled-doc')).toBe(true);
    // Untouched doc skipped by push-only must NOT be dropped
    expect(detailed.mergedDocs.some((d) => d.id === 'untouched')).toBe(true);
  });

  it('guards upload-new race: dedups identical MD5 and saves conflict copy on divergent content', async () => {
    const identical = '# Created simultaneously';
    const localSame = makeDoc({ id: 'same-1', title: 'shared', content: identical });
    const fetchDedup = vi
      .fn()
      // findInkMdFolderId
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({ files: [{ id: 'folder-1', name: 'InkMD' }] }),
      })
      // listRemoteFiles (initially empty -> triggers upload-new)
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({ files: [] }),
      })
      // upload-new race guard findRemoteFileByName finds existing file with matching MD5
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({
          files: [
            {
              id: 'drive-race-same',
              name: 'shared.md',
              modifiedTime: '2027-01-02T01:00:00.000Z',
              md5Checksum: computeMd5Hex(identical),
            },
          ],
        }),
      });
    globalThis.fetch = fetchDedup as unknown as typeof fetch;

    const dedupResult = await runTwoWaySync('tok', [localSame], { mode: 'push-only' });
    expect(dedupResult.pushed).toBe(0);
    expect(dedupResult.conflicts).toBe(0);
    expect(dedupResult.updatedDocs[0]?.driveFileId).toBe('drive-race-same');
    expect(fetchDedup).toHaveBeenCalledTimes(3);

    // Now divergent simultaneous upload-new -> downloads remote as conflict copy & keeps local intact
    const localDiv = makeDoc({ id: 'div-1', title: 'shared', content: '# Desktop text' });
    const fetchConflict = vi
      .fn()
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({ files: [{ id: 'folder-1', name: 'InkMD' }] }),
      })
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({ files: [] }),
      })
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({
          files: [
            {
              id: 'drive-race-div',
              name: 'shared.md',
              modifiedTime: '2027-01-02T02:00:00.000Z',
              md5Checksum: computeMd5Hex('# Phone text'),
            },
          ],
        }),
      })
      // downloadFileContent for conflict copy
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        headers: new Headers(),
        arrayBuffer: async () => new TextEncoder().encode('# Phone text').buffer,
      })
      // uploadFile (PATCH existing id with local content)
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({
          id: 'drive-race-div',
          name: 'shared.md',
          modifiedTime: '2027-01-02T02:00:05.000Z',
        }),
      });
    globalThis.fetch = fetchConflict as unknown as typeof fetch;

    const conflictResult = await runTwoWaySync('tok', [localDiv], { mode: 'push-only' });
    expect(conflictResult.conflicts).toBe(1);
    expect(conflictResult.conflictCopyIds).toHaveLength(1);
    const conflictDoc = conflictResult.updatedDocs.find(
      (d) => d.id === conflictResult.conflictCopyIds[0]
    );
    expect(conflictDoc?.content).toBe('# Phone text');
    expect(conflictDoc?.title).toContain('(conflict ');
    const keptLocal = conflictResult.updatedDocs.find((d) => d.id === 'div-1');
    expect(keptLocal?.content).toBe('# Desktop text');
  });

  it('checks remote name existence and renames linked Drive files', async () => {
    const fetchMock = vi
      .fn()
      // checkRemoteNameExists -> findInkMdFolderId
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({ files: [{ id: 'folder-1', name: 'InkMD' }] }),
      })
      // findRemoteFileByName
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({
          files: [
            { id: 'other-id', name: 'Roadmap.md', modifiedTime: '2027-01-02T00:00:00Z' },
          ],
        }),
      })
      // checkRemoteNameExists excluding matching id -> null
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({ files: [{ id: 'folder-1', name: 'InkMD' }] }),
      })
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({
          files: [
            { id: 'self-id', name: 'Roadmap.md', modifiedTime: '2027-01-02T00:00:00Z' },
          ],
        }),
      })
      // renameRemoteFile PATCH
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({ id: 'self-id', name: 'New Roadmap.md' }),
      });
    globalThis.fetch = fetchMock as unknown as typeof fetch;

    expect(await checkRemoteNameExists('tok', 'roadmap')).toBe('Roadmap.md');
    expect(await checkRemoteNameExists('tok', 'roadmap', 'self-id')).toBeNull();
    expect(await renameRemoteFile('tok', 'self-id', 'New Roadmap')).toBe(true);
    const patchCall = fetchMock.mock.calls[4];
    expect(patchCall?.[1]?.method).toBe('PATCH');
    expect(JSON.parse(String(patchCall?.[1]?.body))).toEqual({ name: 'New Roadmap.md' });
  });

  it('enforces quiet/smart Drive sync notification tiers', () => {
    // Routine background push -> zero toast
    expect(
      selectDriveSyncNotification({
        interactive: false,
        conflicts: 0,
        pulled: 0,
        summary: 'Synced: 1 pushed, 0 pulled',
      })
    ).toBeNull();

    // Pulled notes from another device -> single compact 3s toast
    const pulled = selectDriveSyncNotification({
      interactive: false,
      pulled: 3,
    });
    expect(pulled?.title).toBe('Synced 3 notes from Drive');
    expect(pulled?.durationMs).toBe(3000);

    // Conflict copy saved -> warning toast with Open Copy action
    const conflict = selectDriveSyncNotification({
      interactive: false,
      conflicts: 1,
    });
    expect(conflict?.level).toBe('warning');
    expect(conflict?.actionLabel).toBe('Open Copy');

    // Auth expired -> error toast with Reconnect action
    const expired = selectDriveSyncNotification({
      interactive: false,
      authExpired: true,
    });
    expect(expired?.level).toBe('error');
    expect(expired?.actionLabel).toBe('Reconnect');
  });
});
