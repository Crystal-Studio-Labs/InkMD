import { computeContentHash, createNewDocument, type InkDocument } from '../vault/localStore';

const DRIVE_API = 'https://www.googleapis.com/drive/v3';
const UPLOAD_API = 'https://www.googleapis.com/upload/drive/v3';
const FOLDER_NAME = 'InkMD';
const TOKEN_STORAGE_KEY = 'inkmd_gdrive_token';
const TOKEN_EXPIRES_KEY = 'inkmd_gdrive_token_expires_at';
const ACCOUNT_META_KEY = 'inkmd_gdrive_account_v1';
const PENDING_SYNC_KEY = 'inkmd_gdrive_pending_sync';

export const MAX_REMOTE_FILE_BYTES = 5 * 1024 * 1024; // 5 MB

export interface DriveAccountMeta {
  connected: boolean;
  email?: string;
  lastSyncedAt?: string;
}

export function escapeDriveQueryValue(value: string): string {
  return value.replace(/\\/g, '\\\\').replace(/'/g, "\\'");
}

export function sanitizeDriveFilename(name: string): string {
  const cleaned = name
    .replace(/\.md$/i, '')
    .replace(/[\\/:*?"<>|\x00-\x1f]/g, '_')
    .replace(/\.{2,}/g, '_')
    .trim();
  return cleaned || 'untitled';
}

export type SyncableInkDocument = InkDocument & { pendingDriveSync?: boolean };
export type SyncMode = 'push-only' | 'two-way';

export interface ReconcileOptions {
  mode?: SyncMode;
  targetDocIds?: Set<string>;
}

export interface TwoWaySyncOptions {
  mode?: SyncMode;
  targetDocIds?: Set<string>;
}

export interface MergeSyncResultsOptions {
  purgedTombstoneIds?: string[];
  pulledDocIds?: Set<string>;
}

export interface MergeSyncResultsDetailed {
  mergedDocs: SyncableInkDocument[];
  safeToApplyActiveIds: Set<string>;
  hasMidSyncEdits: boolean;
}

const MD5_SHIFTS = [
  7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
  5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
  4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
  6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
];
const MD5_K = Uint32Array.from({ length: 64 }, (_, i) =>
  Math.floor(Math.abs(Math.sin(i + 1)) * 0x100000000) >>> 0
);

function md5ToLeHex(word: number): string {
  let hex = '';
  for (let i = 0; i < 4; i++) {
    hex += ((word >>> (i * 8)) & 0xff).toString(16).padStart(2, '0');
  }
  return hex;
}

/**
 * Computes lowercase RFC 1321 MD5 hex of UTF-8 bytes to compare directly
 * against Google Drive's `md5Checksum` field.
 */
export function computeMd5Hex(content: string): string {
  const bytes = new TextEncoder().encode(content);
  const bitLen = bytes.length * 8;
  const paddedLen = Math.ceil((bytes.length + 9) / 64) * 64;
  const padded = new Uint8Array(paddedLen);
  padded.set(bytes);
  padded[bytes.length] = 0x80;

  const view = new DataView(padded.buffer);
  view.setUint32(paddedLen - 8, bitLen >>> 0, true);
  view.setUint32(paddedLen - 4, Math.floor(bitLen / 0x100000000) >>> 0, true);

  let a0 = 0x67452301;
  let b0 = 0xefcdab89;
  let c0 = 0x98badcfe;
  let d0 = 0x10325476;
  const m = new Uint32Array(16);

  for (let offset = 0; offset < paddedLen; offset += 64) {
    for (let i = 0; i < 16; i++) {
      m[i] = view.getUint32(offset + i * 4, true);
    }
    let a = a0;
    let b = b0;
    let c = c0;
    let d = d0;

    for (let i = 0; i < 64; i++) {
      let f: number;
      let g: number;
      if (i < 16) {
        f = (b & c) | (~b & d);
        g = i;
      } else if (i < 32) {
        f = (d & b) | (~d & c);
        g = (5 * i + 1) % 16;
      } else if (i < 48) {
        f = b ^ c ^ d;
        g = (3 * i + 5) % 16;
      } else {
        f = c ^ (b | ~d);
        g = (7 * i) % 16;
      }
      const shift = MD5_SHIFTS[i] ?? 0;
      const sum = (a + f + (MD5_K[i] ?? 0) + (m[g] ?? 0)) >>> 0;
      const rotated = ((sum << shift) | (sum >>> (32 - shift))) >>> 0;
      a = d;
      d = c;
      c = b;
      b = (b + rotated) >>> 0;
    }

    a0 = (a0 + a) >>> 0;
    b0 = (b0 + b) >>> 0;
    c0 = (c0 + c) >>> 0;
    d0 = (d0 + d) >>> 0;
  }

  return md5ToLeHex(a0) + md5ToLeHex(b0) + md5ToLeHex(c0) + md5ToLeHex(d0);
}

export function normalizeDriveFilename(name: string): string {
  return `${sanitizeDriveFilename(name)}.md`.toLowerCase();
}

function remoteMd5Matches(content: string, remote: DriveFileMeta): boolean {
  if (!remote.md5Checksum) return false;
  return computeMd5Hex(content) === remote.md5Checksum.toLowerCase();
}

export function formatConflictTimestamp(date: Date = new Date()): string {
  // Second-precision ISO-derived stamp: YYYY-MM-DD HH-mm-ss
  return date.toISOString().slice(0, 19).replace('T', ' ').replace(/:/g, '-');
}

export interface DriveFileMeta {
  id: string;
  name: string;
  modifiedTime: string;
  md5Checksum?: string;
  size?: string;
}

export type SyncOperation =
  | { type: 'upload-new'; localDoc: SyncableInkDocument }
  | { type: 'upload-update'; localDoc: SyncableInkDocument; remoteFile: DriveFileMeta }
  | { type: 'download-new'; remoteFile: DriveFileMeta }
  | { type: 'download-update'; localDoc: SyncableInkDocument; remoteFile: DriveFileMeta }
  | { type: 'delete-remote'; localDoc: SyncableInkDocument; remoteFile: DriveFileMeta }
  | { type: 'conflict-keep-both'; localDoc: SyncableInkDocument; remoteFile: DriveFileMeta }
  | { type: 'noop'; localDoc: SyncableInkDocument };

const SUPPORTED_EXT_RE = /\.(md|markdown|mkd|mdx|txt)$/i;

export function reconcileDocuments(
  localDocs: SyncableInkDocument[],
  remoteFiles: DriveFileMeta[],
  options?: ReconcileOptions
): SyncOperation[] {
  const mode: SyncMode = options?.mode ?? 'two-way';
  const targetDocIds = options?.targetDocIds;
  const operations: SyncOperation[] = [];
  const matchedRemoteIds = new Set<string>();

  for (const local of localDocs) {
    if (targetDocIds && !targetDocIds.has(local.id)) {
      continue;
    }

    const targetName = normalizeDriveFilename(local.title);
    const remote =
      remoteFiles.find((r) => local.driveFileId && r.id === local.driveFileId) ||
      remoteFiles.find((r) => normalizeDriveFilename(r.name) === targetName);

    const lastSyncedMs = local.lastSyncedAt ? new Date(local.lastSyncedAt).getTime() : 0;
    const localUpdatedMs = new Date(local.updatedAt).getTime();
    const currentHash = computeContentHash(local.content);
    const localChanged =
      Boolean(local.pendingDriveSync) ||
      (local.syncedHash ? local.syncedHash !== currentHash : localUpdatedMs > lastSyncedMs);

    // Handle local deletion tombstones
    if (local.deletedAt) {
      if (remote) {
        matchedRemoteIds.add(remote.id);
        operations.push({ type: 'delete-remote', localDoc: local, remoteFile: remote });
      }
      continue;
    }

    // In push-only mode, skip clean untouched notes and never pull remote changes
    if (mode === 'push-only' && !localChanged && local.lastSyncedAt) {
      if (remote) matchedRemoteIds.add(remote.id);
      continue;
    }

    if (!remote) {
      operations.push({ type: 'upload-new', localDoc: local });
      continue;
    }

    matchedRemoteIds.add(remote.id);
    const remoteUpdatedMs = new Date(remote.modifiedTime).getTime();
    const remoteChanged = remoteUpdatedMs > lastSyncedMs + 1000;
    const md5Matched = remoteMd5Matches(local.content, remote);

    if (!local.lastSyncedAt) {
      // Exact content match (e.g. simultaneous identical note creation on two devices):
      // link cleanly with zero duplicates and zero conflict copies.
      if (md5Matched) {
        operations.push({
          type: 'noop',
          localDoc: {
            ...local,
            driveFileId: remote.id,
            lastSyncedAt: remote.modifiedTime,
            syncedHash: currentHash,
            pendingDriveSync: false,
          },
        });
      } else if (!remote.md5Checksum && Math.abs(localUpdatedMs - remoteUpdatedMs) <= 2000) {
        operations.push({
          type: 'noop',
          localDoc: { ...local, driveFileId: remote.id, pendingDriveSync: false },
        });
      } else {
        // First time linking divergent same-named files: keep local & save remote as conflict copy
        operations.push({ type: 'conflict-keep-both', localDoc: local, remoteFile: remote });
      }
      continue;
    }

    if (md5Matched && (localChanged || remoteChanged)) {
      operations.push({
        type: 'noop',
        localDoc: {
          ...local,
          driveFileId: remote.id,
          lastSyncedAt: remote.modifiedTime,
          syncedHash: currentHash,
          pendingDriveSync: false,
        },
      });
      continue;
    }

    if (localChanged && remoteChanged) {
      operations.push({ type: 'conflict-keep-both', localDoc: local, remoteFile: remote });
    } else if (localChanged) {
      operations.push({ type: 'upload-update', localDoc: local, remoteFile: remote });
    } else if (mode === 'two-way' && remoteChanged) {
      operations.push({ type: 'download-update', localDoc: local, remoteFile: remote });
    } else {
      operations.push({ type: 'noop', localDoc: local });
    }
  }

  if (mode === 'two-way') {
    for (const remote of remoteFiles) {
      if (!matchedRemoteIds.has(remote.id) && SUPPORTED_EXT_RE.test(remote.name)) {
        operations.push({ type: 'download-new', remoteFile: remote });
      }
    }
  }

  return operations;
}

/**
 * Merges synced results back into the latest in-memory documents list without
 * clobbering edits the user typed while the sync was in-flight.
 * Also reports which pulled IDs are safe to apply to the active editor buffer.
 */
export function mergeSyncResultsDetailed(
  currentDocs: SyncableInkDocument[],
  syncSnapshotDocs: SyncableInkDocument[],
  syncedResultDocs: SyncableInkDocument[],
  options?: MergeSyncResultsOptions
): MergeSyncResultsDetailed {
  const purgedSet = new Set(options?.purgedTombstoneIds ?? []);
  const pulledSet = options?.pulledDocIds ?? new Set<string>();
  const snapshotMap = new Map(syncSnapshotDocs.map((d) => [d.id, d]));
  const currentMap = new Map(currentDocs.map((d) => [d.id, d]));
  const mergedDocs: SyncableInkDocument[] = [];
  const safeToApplyActiveIds = new Set<string>();
  const seen = new Set<string>();
  let hasMidSyncEdits = false;

  for (const synced of syncedResultDocs) {
    if (purgedSet.has(synced.id) || synced.deletedAt) continue;
    seen.add(synced.id);
    const current = currentMap.get(synced.id);
    const snap = snapshotMap.get(synced.id);

    if (!current || !snap) {
      // Newly pulled doc or conflict copy
      mergedDocs.push({ ...synced, pendingDriveSync: false });
      if (pulledSet.has(synced.id)) {
        safeToApplyActiveIds.add(synced.id);
      }
      continue;
    }

    const editedMidSync =
      current.content !== snap.content ||
      current.title !== snap.title ||
      Boolean(current.deletedAt) !== Boolean(snap.deletedAt);

    if (editedMidSync) {
      hasMidSyncEdits = true;
      // Preserve local mid-sync edits and newly assigned Drive linkage;
      // DO NOT overwrite current.syncedHash or current.lastSyncedAt with un-uploaded snapshot metadata.
      mergedDocs.push({
        ...current,
        driveFileId: synced.driveFileId ?? current.driveFileId,
        pendingDriveSync: true,
      });
    } else {
      mergedDocs.push({
        ...synced,
        pendingDriveSync: false,
      });
      if (pulledSet.has(synced.id) && !current.pendingDriveSync) {
        safeToApplyActiveIds.add(synced.id);
      }
    }
  }

  // Keep untouched docs (e.g. skipped by push-only) and docs created locally while sync was in-flight
  for (const current of currentDocs) {
    if (!seen.has(current.id) && !purgedSet.has(current.id) && !current.deletedAt) {
      mergedDocs.push(current);
    }
  }

  return { mergedDocs, safeToApplyActiveIds, hasMidSyncEdits };
}

/**
 * Merges synced results back into the latest in-memory documents list without
 * clobbering edits the user typed while the sync was in-flight.
 */
export function mergeSyncResults(
  currentDocs: SyncableInkDocument[],
  syncSnapshotDocs: SyncableInkDocument[],
  syncedResultDocs: SyncableInkDocument[],
  purgedTombstoneIds: string[] = []
): SyncableInkDocument[] {
  return mergeSyncResultsDetailed(currentDocs, syncSnapshotDocs, syncedResultDocs, {
    purgedTombstoneIds,
  }).mergedDocs;
}

export function getStoredDriveAccount(): DriveAccountMeta {
  if (typeof localStorage === 'undefined') return { connected: false };
  try {
    const raw = localStorage.getItem(ACCOUNT_META_KEY);
    if (!raw) return { connected: false };
    const parsed = JSON.parse(raw) as Partial<DriveAccountMeta>;
    return {
      connected: Boolean(parsed.connected),
      email: typeof parsed.email === 'string' ? parsed.email : undefined,
      lastSyncedAt: typeof parsed.lastSyncedAt === 'string' ? parsed.lastSyncedAt : undefined,
    };
  } catch {
    return { connected: false };
  }
}

export function saveDriveAccountMeta(meta: DriveAccountMeta): void {
  if (typeof localStorage === 'undefined') return;
  localStorage.setItem(ACCOUNT_META_KEY, JSON.stringify(meta));
}

export function clearDriveAccountMeta(): void {
  if (typeof localStorage === 'undefined') return;
  localStorage.removeItem(ACCOUNT_META_KEY);
}

export function getPendingDriveSync(): boolean {
  if (typeof localStorage === 'undefined') return false;
  return localStorage.getItem(PENDING_SYNC_KEY) === 'true';
}

export function setPendingDriveSync(pending: boolean): void {
  if (typeof localStorage === 'undefined') return;
  if (pending) {
    localStorage.setItem(PENDING_SYNC_KEY, 'true');
  } else {
    localStorage.removeItem(PENDING_SYNC_KEY);
  }
}

export function getStoredDriveToken(): string | null {
  if (typeof sessionStorage === 'undefined') return null;
  const token = sessionStorage.getItem(TOKEN_STORAGE_KEY);
  if (!token) return null;
  const expiresAtRaw = sessionStorage.getItem(TOKEN_EXPIRES_KEY);
  if (expiresAtRaw) {
    const expiresAt = Number(expiresAtRaw);
    if (Number.isFinite(expiresAt) && Date.now() >= expiresAt - 30_000) {
      sessionStorage.removeItem(TOKEN_STORAGE_KEY);
      sessionStorage.removeItem(TOKEN_EXPIRES_KEY);
      return null;
    }
  }
  return token;
}

export function clearDriveToken(disconnectAccount = true): void {
  if (typeof sessionStorage !== 'undefined') {
    sessionStorage.removeItem(TOKEN_STORAGE_KEY);
    sessionStorage.removeItem(TOKEN_EXPIRES_KEY);
  }
  if (typeof localStorage !== 'undefined') {
    localStorage.removeItem(TOKEN_STORAGE_KEY);
  }
  if (disconnectAccount) {
    clearDriveAccountMeta();
    setPendingDriveSync(false);
  }
}

function loadGisScript(): Promise<void> {
  return new Promise((resolve, reject) => {
    const w = window as unknown as { google?: any };
    if (w.google?.accounts?.oauth2) {
      resolve();
      return;
    }
    const existing = document.querySelector<HTMLScriptElement>('script[data-inkmd-gis="true"]');
    if (existing) {
      const onLoad = () => {
        existing.removeEventListener('load', onLoad);
        existing.removeEventListener('error', onError);
        resolve();
      };
      const onError = () => {
        existing.removeEventListener('load', onLoad);
        existing.removeEventListener('error', onError);
        existing.remove();
        reject(new Error('Failed to load Google Identity script'));
      };
      existing.addEventListener('load', onLoad);
      existing.addEventListener('error', onError);
      return;
    }
    const script = document.createElement('script');
    script.src = 'https://accounts.google.com/gsi/client';
    script.async = true;
    script.defer = true;
    script.dataset.inkmdGis = 'true';
    script.onload = () => resolve();
    script.onerror = () => {
      script.remove();
      reject(new Error('Failed to load Google Identity Services'));
    };
    document.head.appendChild(script);
  });
}

async function fetchDriveAccountEmail(token: string): Promise<string | undefined> {
  try {
    const res = await fetch(`${DRIVE_API}/about?fields=user(emailAddress)`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    if (!res.ok) return undefined;
    const data = (await res.json()) as { user?: { emailAddress?: string } };
    return data.user?.emailAddress;
  } catch {
    return undefined;
  }
}

export async function requestDriveAuth(
  clientId: string,
  options?: { silent?: boolean; loginHint?: string }
): Promise<{ token: string; email?: string }> {
  await loadGisScript();
  const silent = options?.silent ?? false;
  const loginHint = options?.loginHint ?? getStoredDriveAccount().email;

  const { token, expiresIn } = await new Promise<{ token: string; expiresIn: number }>(
    (resolve, reject) => {
      const google = (window as unknown as { google?: any }).google;
      if (!google?.accounts?.oauth2) {
        reject(new Error('Google Identity Services unavailable.'));
        return;
      }

      const tokenClient = google.accounts.oauth2.initTokenClient({
        client_id: clientId,
        scope: 'https://www.googleapis.com/auth/drive.file',
        ...(loginHint ? { hint: loginHint } : {}),
        callback: (response: { access_token?: string; expires_in?: number; error?: string }) => {
          if (response.error || !response.access_token) {
            reject(new Error(response.error || 'Failed to obtain Google Drive token'));
            return;
          }
          const ttlSeconds = Number(response.expires_in) || 3500;
          sessionStorage.setItem(TOKEN_STORAGE_KEY, response.access_token);
          sessionStorage.setItem(TOKEN_EXPIRES_KEY, String(Date.now() + ttlSeconds * 1000));
          resolve({ token: response.access_token, expiresIn: ttlSeconds });
        },
        error_callback: (err: { type?: string; message?: string }) => {
          reject(new Error(err?.message || err?.type || 'Google auth cancelled'));
        },
      });

      tokenClient.requestAccessToken({
        prompt: silent ? '' : loginHint ? '' : 'consent',
      });
    }
  );

  void expiresIn;
  const prevMeta = getStoredDriveAccount();
  const fetchedEmail = await fetchDriveAccountEmail(token);
  const email = fetchedEmail ?? prevMeta.email;
  saveDriveAccountMeta({
    connected: true,
    email,
    lastSyncedAt: prevMeta.lastSyncedAt,
  });

  return { token, email };
}

function handleAuthFailure(status: number): void {
  if (status === 401) {
    // Clear short-lived token only; keep account metadata for silent renewal
    clearDriveToken(false);
    throw new Error('AUTH_EXPIRED');
  }
}

async function findInkMdFolderId(token: string): Promise<string | null> {
  const escapedFolder = escapeDriveQueryValue(FOLDER_NAME);
  const query = encodeURIComponent(
    `name='${escapedFolder}' and mimeType='application/vnd.google-apps.folder' and trashed=false`
  );
  const res = await fetch(`${DRIVE_API}/files?q=${query}&fields=files(id,name)`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  handleAuthFailure(res.status);
  if (!res.ok) throw new Error(`Drive folder lookup failed (${res.status})`);
  const data = (await res.json()) as { files?: Array<{ id: string }> };
  return data.files && data.files.length > 0 && data.files[0] ? data.files[0].id : null;
}

async function ensureInkMdFolder(token: string): Promise<string> {
  const existingId = await findInkMdFolderId(token);
  if (existingId) return existingId;

  const createRes = await fetch(`${DRIVE_API}/files`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      name: FOLDER_NAME,
      mimeType: 'application/vnd.google-apps.folder',
    }),
  });
  handleAuthFailure(createRes.status);
  if (!createRes.ok) throw new Error(`Drive folder creation failed (${createRes.status})`);
  const created = (await createRes.json()) as { id: string };
  return created.id;
}

async function findRemoteFileByName(
  token: string,
  folderId: string,
  title: string,
  excludeDriveFileId?: string
): Promise<DriveFileMeta | null> {
  const targetSafe = `${sanitizeDriveFilename(title)}.md`;
  const targetNorm = targetSafe.toLowerCase();
  const escapedFolderId = escapeDriveQueryValue(folderId);
  const escapedName = escapeDriveQueryValue(targetSafe);
  const query = encodeURIComponent(
    `'${escapedFolderId}' in parents and name='${escapedName}' and trashed=false`
  );
  const res = await fetch(
    `${DRIVE_API}/files?q=${query}&fields=files(id,name,modifiedTime,md5Checksum,size)&pageSize=20`,
    { headers: { Authorization: `Bearer ${token}` } }
  );
  handleAuthFailure(res.status);
  if (!res.ok) return null;
  const data = (await res.json()) as { files?: DriveFileMeta[] };
  const match = (data.files ?? []).find(
    (f) => f.id !== excludeDriveFileId && normalizeDriveFilename(f.name) === targetNorm
  );
  return match ?? null;
}

/**
 * Checks whether another active file with the same normalized basename already
 * exists inside the user's `InkMD/` Google Drive folder. Returns the remote
 * filename when a collision is found, or `null` if available / offline.
 */
export async function checkRemoteNameExists(
  token: string,
  title: string,
  excludeDriveFileId?: string
): Promise<string | null> {
  try {
    const folderId = await findInkMdFolderId(token);
    if (!folderId) return null;
    const match = await findRemoteFileByName(token, folderId, title, excludeDriveFileId);
    return match ? match.name : null;
  } catch (err) {
    if (err instanceof Error && err.message === 'AUTH_EXPIRED') {
      throw err;
    }
    return null;
  }
}

/**
 * Renames a linked Google Drive file's metadata `name` without re-uploading its body.
 */
export async function renameRemoteFile(
  token: string,
  driveFileId: string,
  newTitle: string
): Promise<boolean> {
  try {
    const safeName = `${sanitizeDriveFilename(newTitle)}.md`;
    const res = await fetch(`${DRIVE_API}/files/${encodeURIComponent(driveFileId)}`, {
      method: 'PATCH',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ name: safeName }),
    });
    handleAuthFailure(res.status);
    return res.ok;
  } catch (err) {
    if (err instanceof Error && err.message === 'AUTH_EXPIRED') {
      throw err;
    }
    return false;
  }
}

export async function listRemoteFiles(token: string, folderId: string): Promise<DriveFileMeta[]> {
  const escapedFolderId = escapeDriveQueryValue(folderId);
  const query = encodeURIComponent(`'${escapedFolderId}' in parents and trashed=false`);
  const allFiles: DriveFileMeta[] = [];
  let pageToken: string | undefined;

  do {
    const tokenParam = pageToken ? `&pageToken=${encodeURIComponent(pageToken)}` : '';
    const res = await fetch(
      `${DRIVE_API}/files?q=${query}&fields=nextPageToken,files(id,name,modifiedTime,md5Checksum,size)&pageSize=200${tokenParam}`,
      { headers: { Authorization: `Bearer ${token}` } }
    );
    handleAuthFailure(res.status);
    if (!res.ok) throw new Error(`Drive file list failed (${res.status})`);
    const data = (await res.json()) as { files?: DriveFileMeta[]; nextPageToken?: string };
    if (data.files) {
      allFiles.push(...data.files);
    }
    pageToken = data.nextPageToken;
  } while (pageToken);

  return allFiles;
}

async function downloadFileContent(token: string, fileId: string): Promise<string> {
  const res = await fetch(`${DRIVE_API}/files/${encodeURIComponent(fileId)}?alt=media`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  handleAuthFailure(res.status);
  if (!res.ok) throw new Error(`Drive download failed (${res.status})`);
  const contentLength = Number(res.headers.get('content-length') ?? 0);
  if (contentLength > MAX_REMOTE_FILE_BYTES) {
    throw new Error('Remote file exceeds 5 MB limit');
  }
  const buffer = await res.arrayBuffer();
  if (buffer.byteLength > MAX_REMOTE_FILE_BYTES) {
    throw new Error('Remote file exceeds 5 MB limit');
  }
  return new TextDecoder('utf-8', { fatal: false }).decode(buffer);
}

async function deleteRemoteFile(token: string, fileId: string): Promise<void> {
  const res = await fetch(`${DRIVE_API}/files/${encodeURIComponent(fileId)}`, {
    method: 'PATCH',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ trashed: true }),
  });
  handleAuthFailure(res.status);
  if (!res.ok && res.status !== 404) {
    throw new Error(`Drive delete failed (${res.status})`);
  }
}

async function uploadFile(
  token: string,
  folderId: string,
  filename: string,
  content: string,
  existingId?: string
): Promise<DriveFileMeta> {
  const safeBase = sanitizeDriveFilename(filename);
  const safeName = `${safeBase}.md`;
  const metadata = existingId
    ? { name: safeName }
    : { name: safeName, parents: [folderId], mimeType: 'text/markdown' };

  const form = new FormData();
  form.append('metadata', new Blob([JSON.stringify(metadata)], { type: 'application/json' }));
  form.append('file', new Blob([content], { type: 'text/markdown' }));

  const url = existingId
    ? `${UPLOAD_API}/files/${encodeURIComponent(existingId)}?uploadType=multipart&fields=id,name,modifiedTime,md5Checksum`
    : `${UPLOAD_API}/files?uploadType=multipart&fields=id,name,modifiedTime,md5Checksum`;

  const res = await fetch(url, {
    method: existingId ? 'PATCH' : 'POST',
    headers: { Authorization: `Bearer ${token}` },
    body: form,
  });
  handleAuthFailure(res.status);
  if (!res.ok) throw new Error(`Drive upload failed (${res.status})`);
  return (await res.json()) as DriveFileMeta;
}

export interface TwoWaySyncResult {
  updatedDocs: SyncableInkDocument[];
  purgedTombstoneIds: string[];
  pulledDocIds: string[];
  conflictCopyIds: string[];
  pulledCount: number;
  summary: string;
  lastSyncedAt: string;
  pushed: number;
  pulled: number;
  deleted: number;
  conflicts: number;
}

export async function runTwoWaySync(
  token: string,
  localDocs: SyncableInkDocument[],
  options?: TwoWaySyncOptions
): Promise<TwoWaySyncResult> {
  const mode: SyncMode = options?.mode ?? 'two-way';
  const targetDocIds = options?.targetDocIds;
  const folderId = await ensureInkMdFolder(token);
  const remoteFiles = await listRemoteFiles(token, folderId);
  const ops = reconcileDocuments(localDocs, remoteFiles, { mode, targetDocIds });

  const resultDocs: SyncableInkDocument[] = [];
  const purgedTombstoneIds: string[] = [];
  const pulledDocIds: string[] = [];
  const conflictCopyIds: string[] = [];
  let pushed = 0;
  let pulled = 0;
  let deleted = 0;
  let conflicts = 0;

  const saveConflictCopy = async (
    localDoc: SyncableInkDocument,
    remoteFile: DriveFileMeta
  ): Promise<void> => {
    const remoteContent = await downloadFileContent(token, remoteFile.id);
    const stamp = formatConflictTimestamp();
    const conflictTitle = `${sanitizeDriveFilename(localDoc.title)} (conflict ${stamp})`;
    const conflictDoc: SyncableInkDocument = createNewDocument(conflictTitle, remoteContent);
    conflictDoc.pendingDriveSync = false;
    resultDocs.push(conflictDoc);
    conflictCopyIds.push(conflictDoc.id);

    const meta = await uploadFile(
      token,
      folderId,
      localDoc.title,
      localDoc.content,
      remoteFile.id
    );
    resultDocs.push({
      ...localDoc,
      driveFileId: meta.id,
      lastSyncedAt: meta.modifiedTime,
      syncedHash: computeContentHash(localDoc.content),
      pendingDriveSync: false,
    });
    conflicts++;
  };

  for (const op of ops) {
    if (op.type === 'noop') {
      resultDocs.push(op.localDoc);
    } else if (op.type === 'delete-remote') {
      await deleteRemoteFile(token, op.remoteFile.id);
      purgedTombstoneIds.push(op.localDoc.id);
      deleted++;
    } else if (op.type === 'upload-new') {
      // Same-name upload race guard: check Drive right before creating a new file
      const raceExisting = await findRemoteFileByName(token, folderId, op.localDoc.title);
      if (raceExisting) {
        if (remoteMd5Matches(op.localDoc.content, raceExisting)) {
          resultDocs.push({
            ...op.localDoc,
            driveFileId: raceExisting.id,
            lastSyncedAt: raceExisting.modifiedTime,
            syncedHash: computeContentHash(op.localDoc.content),
            pendingDriveSync: false,
          });
        } else {
          await saveConflictCopy(op.localDoc, raceExisting);
        }
        continue;
      }

      const meta = await uploadFile(token, folderId, op.localDoc.title, op.localDoc.content);
      resultDocs.push({
        ...op.localDoc,
        driveFileId: meta.id,
        lastSyncedAt: meta.modifiedTime,
        syncedHash: computeContentHash(op.localDoc.content),
        pendingDriveSync: false,
      });
      pushed++;
    } else if (op.type === 'upload-update') {
      // Re-verify MD5 / remote modification right before uploading
      if (remoteMd5Matches(op.localDoc.content, op.remoteFile)) {
        resultDocs.push({
          ...op.localDoc,
          driveFileId: op.remoteFile.id,
          lastSyncedAt: op.remoteFile.modifiedTime,
          syncedHash: computeContentHash(op.localDoc.content),
          pendingDriveSync: false,
        });
        continue;
      }
      const lastSyncedMs = op.localDoc.lastSyncedAt ? new Date(op.localDoc.lastSyncedAt).getTime() : 0;
      const remoteUpdatedMs = new Date(op.remoteFile.modifiedTime).getTime();
      if (remoteUpdatedMs > lastSyncedMs + 1000) {
        await saveConflictCopy(op.localDoc, op.remoteFile);
        continue;
      }

      const meta = await uploadFile(
        token,
        folderId,
        op.localDoc.title,
        op.localDoc.content,
        op.remoteFile.id
      );
      resultDocs.push({
        ...op.localDoc,
        driveFileId: meta.id,
        lastSyncedAt: meta.modifiedTime,
        syncedHash: computeContentHash(op.localDoc.content),
        pendingDriveSync: false,
      });
      pushed++;
    } else if (op.type === 'download-update') {
      if (mode === 'push-only') continue;
      const content = await downloadFileContent(token, op.remoteFile.id);
      resultDocs.push({
        ...op.localDoc,
        content,
        updatedAt: op.remoteFile.modifiedTime,
        driveFileId: op.remoteFile.id,
        lastSyncedAt: op.remoteFile.modifiedTime,
        syncedHash: computeContentHash(content),
        pendingDriveSync: false,
      });
      pulledDocIds.push(op.localDoc.id);
      pulled++;
    } else if (op.type === 'download-new') {
      if (mode === 'push-only') continue;
      if (op.remoteFile.size && Number(op.remoteFile.size) > MAX_REMOTE_FILE_BYTES) {
        continue;
      }
      const content = await downloadFileContent(token, op.remoteFile.id);
      const baseTitle = sanitizeDriveFilename(op.remoteFile.name);
      const doc: SyncableInkDocument = createNewDocument(baseTitle, content);
      doc.updatedAt = op.remoteFile.modifiedTime;
      doc.driveFileId = op.remoteFile.id;
      doc.lastSyncedAt = op.remoteFile.modifiedTime;
      doc.syncedHash = computeContentHash(content);
      doc.pendingDriveSync = false;
      resultDocs.push(doc);
      pulledDocIds.push(doc.id);
      pulled++;
    } else if (op.type === 'conflict-keep-both') {
      if (remoteMd5Matches(op.localDoc.content, op.remoteFile)) {
        resultDocs.push({
          ...op.localDoc,
          driveFileId: op.remoteFile.id,
          lastSyncedAt: op.remoteFile.modifiedTime,
          syncedHash: computeContentHash(op.localDoc.content),
          pendingDriveSync: false,
        });
        continue;
      }
      await saveConflictCopy(op.localDoc, op.remoteFile);
    }
  }

  // Tombstones with no matching remote file can be safely cleaned up
  for (const doc of localDocs) {
    if (
      doc.deletedAt &&
      (!targetDocIds || targetDocIds.has(doc.id)) &&
      !purgedTombstoneIds.includes(doc.id)
    ) {
      purgedTombstoneIds.push(doc.id);
    }
  }

  const lastSyncedAt = new Date().toISOString();
  const prevMeta = getStoredDriveAccount();
  saveDriveAccountMeta({
    connected: true,
    email: prevMeta.email,
    lastSyncedAt,
  });
  if (mode === 'two-way' || !targetDocIds) {
    setPendingDriveSync(false);
  }

  const parts = [`${pushed} pushed`, `${pulled} pulled`];
  if (deleted > 0) parts.push(`${deleted} deleted`);
  if (conflicts > 0) parts.push(`${conflicts} conflicts preserved`);

  return {
    updatedDocs: resultDocs,
    purgedTombstoneIds,
    pulledDocIds,
    conflictCopyIds,
    pulledCount: pulled,
    summary: `Synced: ${parts.join(', ')}`,
    lastSyncedAt,
    pushed,
    pulled,
    deleted,
    conflicts,
  };
}
