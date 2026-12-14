import { computeContentHash, createNewDocument, type InkDocument } from '../vault/localStore';

const DRIVE_API = 'https://www.googleapis.com/drive/v3';
const UPLOAD_API = 'https://www.googleapis.com/upload/drive/v3';
const FOLDER_NAME = 'InkMD';
const TOKEN_STORAGE_KEY = 'inkmd_gdrive_token';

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

export interface DriveFileMeta {
  id: string;
  name: string;
  modifiedTime: string;
  md5Checksum?: string;
}

export type SyncOperation =
  | { type: 'upload-new'; localDoc: InkDocument }
  | { type: 'upload-update'; localDoc: InkDocument; remoteFile: DriveFileMeta }
  | { type: 'download-new'; remoteFile: DriveFileMeta }
  | { type: 'download-update'; localDoc: InkDocument; remoteFile: DriveFileMeta }
  | { type: 'conflict-keep-both'; localDoc: InkDocument; remoteFile: DriveFileMeta }
  | { type: 'noop'; localDoc: InkDocument };

export function reconcileDocuments(
  localDocs: InkDocument[],
  remoteFiles: DriveFileMeta[]
): SyncOperation[] {
  const operations: SyncOperation[] = [];
  const matchedRemoteIds = new Set<string>();

  const normalizeName = (title: string) =>
    (title.endsWith('.md') ? title : `${title}.md`).toLowerCase();

  for (const local of localDocs) {
    const targetName = normalizeName(local.title);
    const remote =
      remoteFiles.find((r) => local.driveFileId && r.id === local.driveFileId) ||
      remoteFiles.find((r) => r.name.toLowerCase() === targetName);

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
      // First time linking same-named files: avoid losing either if timestamps differ
      if (Math.abs(localUpdatedMs - remoteUpdatedMs) <= 2000) {
        operations.push({ type: 'noop', localDoc: { ...local, driveFileId: remote.id } });
      } else if (localUpdatedMs > remoteUpdatedMs) {
        operations.push({ type: 'upload-update', localDoc: local, remoteFile: remote });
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
    if (!matchedRemoteIds.has(remote.id) && remote.name.toLowerCase().endsWith('.md')) {
      operations.push({ type: 'download-new', remoteFile: remote });
    }
  }

  return operations;
}

export function getStoredDriveToken(): string | null {
  return sessionStorage.getItem(TOKEN_STORAGE_KEY);
}

export function clearDriveToken(): void {
  sessionStorage.removeItem(TOKEN_STORAGE_KEY);
  localStorage.removeItem(TOKEN_STORAGE_KEY);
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
      existing.addEventListener('load', () => resolve());
      existing.addEventListener('error', () => reject(new Error('Failed to load Google Identity script')));
      return;
    }
    const script = document.createElement('script');
    script.src = 'https://accounts.google.com/gsi/client';
    script.async = true;
    script.defer = true;
    script.dataset.inkmdGis = 'true';
    script.onload = () => resolve();
    script.onerror = () => reject(new Error('Failed to load Google Identity Services'));
    document.head.appendChild(script);
  });
}

export async function requestDriveAuth(clientId: string): Promise<string> {
  await loadGisScript();
  return new Promise((resolve, reject) => {
    const google = (window as unknown as { google?: any }).google;
    if (!google?.accounts?.oauth2) {
      reject(new Error('Google Identity Services unavailable.'));
      return;
    }

    const tokenClient = google.accounts.oauth2.initTokenClient({
      client_id: clientId,
      scope: 'https://www.googleapis.com/auth/drive.file',
      callback: (response: { access_token?: string; error?: string }) => {
        if (response.error || !response.access_token) {
          reject(new Error(response.error || 'Failed to obtain Google Drive token'));
          return;
        }
        sessionStorage.setItem(TOKEN_STORAGE_KEY, response.access_token);
        resolve(response.access_token);
      },
    });

    tokenClient.requestAccessToken({ prompt: 'consent' });
  });
}

async function ensureInkMdFolder(token: string): Promise<string> {
  const escapedFolder = escapeDriveQueryValue(FOLDER_NAME);
  const query = encodeURIComponent(
    `name='${escapedFolder}' and mimeType='application/vnd.google-apps.folder' and trashed=false`
  );
  const res = await fetch(`${DRIVE_API}/files?q=${query}&fields=files(id,name)`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (res.status === 401) {
    clearDriveToken();
    throw new Error('AUTH_EXPIRED');
  }
  if (!res.ok) throw new Error(`Drive folder lookup failed (${res.status})`);
  const data = await res.json();
  if (data.files?.length > 0) return data.files[0].id;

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
  if (!createRes.ok) throw new Error(`Drive folder creation failed (${createRes.status})`);
  const created = await createRes.json();
  return created.id;
}

async function listRemoteFiles(token: string, folderId: string): Promise<DriveFileMeta[]> {
  const escapedFolderId = escapeDriveQueryValue(folderId);
  const query = encodeURIComponent(`'${escapedFolderId}' in parents and trashed=false`);
  const res = await fetch(
    `${DRIVE_API}/files?q=${query}&fields=files(id,name,modifiedTime,md5Checksum)&pageSize=200`,
    { headers: { Authorization: `Bearer ${token}` } }
  );
  if (res.status === 401) {
    clearDriveToken();
    throw new Error('AUTH_EXPIRED');
  }
  if (!res.ok) throw new Error(`Drive file list failed (${res.status})`);
  const data = await res.json();
  return data.files ?? [];
}

async function downloadFileContent(token: string, fileId: string): Promise<string> {
  const res = await fetch(`${DRIVE_API}/files/${fileId}?alt=media`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!res.ok) throw new Error(`Drive download failed (${res.status})`);
  return res.text();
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
    ? `${UPLOAD_API}/files/${existingId}?uploadType=multipart&fields=id,name,modifiedTime,md5Checksum`
    : `${UPLOAD_API}/files?uploadType=multipart&fields=id,name,modifiedTime,md5Checksum`;

  const res = await fetch(url, {
    method: existingId ? 'PATCH' : 'POST',
    headers: { Authorization: `Bearer ${token}` },
    body: form,
  });
  if (!res.ok) throw new Error(`Drive upload failed (${res.status})`);
  return res.json();
}

export async function runTwoWaySync(
  token: string,
  localDocs: InkDocument[]
): Promise<{ updatedDocs: InkDocument[]; summary: string }> {
  const folderId = await ensureInkMdFolder(token);
  const remoteFiles = await listRemoteFiles(token, folderId);
  const ops = reconcileDocuments(localDocs, remoteFiles);

  const resultDocs: InkDocument[] = [];
  let pushed = 0;
  let pulled = 0;
  let conflicts = 0;

  for (const op of ops) {
    if (op.type === 'noop') {
      resultDocs.push(op.localDoc);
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
      const stamp = new Date().toISOString().slice(0, 16).replace('T', ' ').replace(':', '-');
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

  return {
    updatedDocs: resultDocs,
    summary: `Synced: ${pushed} pushed, ${pulled} pulled, ${conflicts} conflicts preserved`,
  };
}
