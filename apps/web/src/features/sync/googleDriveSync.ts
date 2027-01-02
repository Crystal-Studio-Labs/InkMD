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
  | { type: 'upload-new'; localDoc: InkDocument }
  | { type: 'upload-update'; localDoc: InkDocument; remoteFile: DriveFileMeta }
  | { type: 'download-new'; remoteFile: DriveFileMeta }
  | { type: 'download-update'; localDoc: InkDocument; remoteFile: DriveFileMeta }
  | { type: 'delete-remote'; localDoc: InkDocument; remoteFile: DriveFileMeta }
  | { type: 'conflict-keep-both'; localDoc: InkDocument; remoteFile: DriveFileMeta }
  | { type: 'noop'; localDoc: InkDocument };

const SUPPORTED_EXT_RE = /\.(md|markdown|mkd|mdx|txt)$/i;

export function reconcileDocuments(
  localDocs: InkDocument[],
  remoteFiles: DriveFileMeta[]
): SyncOperation[] {
  const operations: SyncOperation[] = [];
  const matchedRemoteIds = new Set<string>();

  const normalizeName = (title: string) =>
    (title.toLowerCase().endsWith('.md') ? title : `${title}.md`).toLowerCase();

  for (const local of localDocs) {
    const targetName = normalizeName(local.title);
    const remote =
      remoteFiles.find((r) => local.driveFileId && r.id === local.driveFileId) ||
      remoteFiles.find((r) => r.name.toLowerCase() === targetName);

    // Handle local deletion tombstones
    if (local.deletedAt) {
      if (remote) {
        matchedRemoteIds.add(remote.id);
        operations.push({ type: 'delete-remote', localDoc: local, remoteFile: remote });
      }
      continue;
    }

    if (!remote) {
      operations.push({ type: 'upload-new', localDoc: local });
      continue;
    }

    matchedRemoteIds.add(remote.id);

    const lastSyncedMs = local.lastSyncedAt ? new Date(local.lastSyncedAt).getTime() : 0;
    const localUpdatedMs = new Date(local.updatedAt).getTime();
    const remoteUpdatedMs = new Date(remote.modifiedTime).getTime();

    const currentHash = computeContentHash(local.content);
    const localChanged = local.syncedHash
      ? local.syncedHash !== currentHash
      : localUpdatedMs > lastSyncedMs;
    const remoteChanged = remoteUpdatedMs > lastSyncedMs + 1000;

    if (!local.lastSyncedAt) {
      // First time linking same-named files: never silently overwrite remote without conflict copy
      if (Math.abs(localUpdatedMs - remoteUpdatedMs) <= 2000) {
        operations.push({ type: 'noop', localDoc: { ...local, driveFileId: remote.id } });
      } else {
        operations.push({ type: 'conflict-keep-both', localDoc: local, remoteFile: remote });
      }
      continue;
    }

    if (localChanged && remoteChanged) {
      operations.push({ type: 'conflict-keep-both', localDoc: local, remoteFile: remote });
    } else if (localChanged) {
      operations.push({ type: 'upload-update', localDoc: local, remoteFile: remote });
    } else if (remoteChanged) {
      operations.push({ type: 'download-update', localDoc: local, remoteFile: remote });
    } else {
      operations.push({ type: 'noop', localDoc: local });
    }
  }

  for (const remote of remoteFiles) {
    if (!matchedRemoteIds.has(remote.id) && SUPPORTED_EXT_RE.test(remote.name)) {
      operations.push({ type: 'download-new', remoteFile: remote });
    }
  }

  return operations;
}

/**
 * Merges synced results back into the latest in-memory documents list without
 * clobbering edits the user typed while the sync was in-flight.
 */
export function mergeSyncResults(
  currentDocs: InkDocument[],
  syncSnapshotDocs: InkDocument[],
  syncedResultDocs: InkDocument[],
  purgedTombstoneIds: string[] = []
): InkDocument[] {
  const purgedSet = new Set(purgedTombstoneIds);
  const snapshotMap = new Map(syncSnapshotDocs.map((d) => [d.id, d]));
  const currentMap = new Map(currentDocs.map((d) => [d.id, d]));
  const merged: InkDocument[] = [];
  const seen = new Set<string>();

  for (const synced of syncedResultDocs) {
    if (purgedSet.has(synced.id) || synced.deletedAt) continue;
    seen.add(synced.id);
    const current = currentMap.get(synced.id);
    const snap = snapshotMap.get(synced.id);

    if (!current || !snap) {
      // Newly pulled doc or conflict copy
      merged.push(synced);
      continue;
    }

    const editedMidSync =
      current.content !== snap.content ||
      current.title !== snap.title ||
      Boolean(current.deletedAt) !== Boolean(snap.deletedAt);

    if (editedMidSync) {
      // Preserve local mid-sync edits while keeping updated Drive linkage
      merged.push({
        ...current,
        driveFileId: synced.driveFileId ?? current.driveFileId,
        lastSyncedAt: synced.lastSyncedAt ?? current.lastSyncedAt,
        syncedHash: synced.syncedHash ?? current.syncedHash,
      });
    } else {
      merged.push(synced);
    }
  }

  // Keep any docs created locally while sync was in-flight
  for (const current of currentDocs) {
    if (!seen.has(current.id) && !purgedSet.has(current.id) && !current.deletedAt) {
      if (!snapshotMap.has(current.id)) {
        merged.push(current);
      }
    }
  }

  return merged;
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

async function ensureInkMdFolder(token: string): Promise<string> {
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
  if (data.files && data.files.length > 0 && data.files[0]) return data.files[0].id;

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
  updatedDocs: InkDocument[];
  purgedTombstoneIds: string[];
  summary: string;
  lastSyncedAt: string;
  pushed: number;
  pulled: number;
  deleted: number;
  conflicts: number;
}

export async function runTwoWaySync(
  token: string,
  localDocs: InkDocument[]
): Promise<TwoWaySyncResult> {
  const folderId = await ensureInkMdFolder(token);
  const remoteFiles = await listRemoteFiles(token, folderId);
  const ops = reconcileDocuments(localDocs, remoteFiles);

  const resultDocs: InkDocument[] = [];
  const purgedTombstoneIds: string[] = [];
  let pushed = 0;
  let pulled = 0;
  let deleted = 0;
  let conflicts = 0;

  for (const op of ops) {
    if (op.type === 'noop') {
      resultDocs.push(op.localDoc);
    } else if (op.type === 'delete-remote') {
      await deleteRemoteFile(token, op.remoteFile.id);
      purgedTombstoneIds.push(op.localDoc.id);
      deleted++;
    } else if (op.type === 'upload-new') {
      const meta = await uploadFile(token, folderId, op.localDoc.title, op.localDoc.content);
      resultDocs.push({
        ...op.localDoc,
        driveFileId: meta.id,
        lastSyncedAt: meta.modifiedTime,
        syncedHash: computeContentHash(op.localDoc.content),
      });
      pushed++;
    } else if (op.type === 'upload-update') {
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
      });
      pushed++;
    } else if (op.type === 'download-update') {
      const content = await downloadFileContent(token, op.remoteFile.id);
      resultDocs.push({
        ...op.localDoc,
        content,
        updatedAt: op.remoteFile.modifiedTime,
        driveFileId: op.remoteFile.id,
        lastSyncedAt: op.remoteFile.modifiedTime,
        syncedHash: computeContentHash(content),
      });
      pulled++;
    } else if (op.type === 'download-new') {
      if (op.remoteFile.size && Number(op.remoteFile.size) > MAX_REMOTE_FILE_BYTES) {
        continue;
      }
      const content = await downloadFileContent(token, op.remoteFile.id);
      const baseTitle = sanitizeDriveFilename(op.remoteFile.name);
      const doc = createNewDocument(baseTitle, content);
      doc.updatedAt = op.remoteFile.modifiedTime;
      doc.driveFileId = op.remoteFile.id;
      doc.lastSyncedAt = op.remoteFile.modifiedTime;
      doc.syncedHash = computeContentHash(content);
      resultDocs.push(doc);
      pulled++;
    } else if (op.type === 'conflict-keep-both') {
      const remoteContent = await downloadFileContent(token, op.remoteFile.id);
      const stamp = formatConflictTimestamp();
      const conflictTitle = `${sanitizeDriveFilename(op.localDoc.title)} (conflict ${stamp})`;
      const conflictDoc = createNewDocument(conflictTitle, remoteContent);
      resultDocs.push(conflictDoc);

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
      });
      conflicts++;
    }
  }

  // Tombstones with no matching remote file can be safely cleaned up
  for (const doc of localDocs) {
    if (doc.deletedAt && !purgedTombstoneIds.includes(doc.id)) {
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
  setPendingDriveSync(false);

  const parts = [`${pushed} pushed`, `${pulled} pulled`];
  if (deleted > 0) parts.push(`${deleted} deleted`);
  if (conflicts > 0) parts.push(`${conflicts} conflicts preserved`);

  return {
    updatedDocs: resultDocs,
    purgedTombstoneIds,
    summary: `Synced: ${parts.join(', ')}`,
    lastSyncedAt,
    pushed,
    pulled,
    deleted,
    conflicts,
  };
}
