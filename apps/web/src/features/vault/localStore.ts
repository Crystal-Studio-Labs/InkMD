export interface InkDocument {
  id: string;
  title: string;
  content: string;
  createdAt: string;
  updatedAt: string;
  driveFileId?: string;
  lastSyncedAt?: string;
  syncedHash?: string;
  deletedAt?: string;
}

const DB_NAME = 'inkmd_vault_db';
const DB_VERSION = 1;
const STORE_NAME = 'documents';
const LEGACY_STORAGE_KEY = 'inkmd_autosave_doc';
const ACTIVE_DOC_KEY = 'inkmd_active_doc_id';

export const DEFAULT_WELCOME_MARKDOWN = `# InkMD Editor

InkMD is a clean, precise, local-first Markdown editor built for **typography**, **speed**, and **clarity**.

## Interface Controls
- ⌨️ **CodeMirror 6** editor with folding & search (\`Ctrl+F\`)
- 👁️ **Live Preview** with synchronized scrolling & centered reading width
- ⌘K **Command Palette** for instant actions
- ☁️ **Google Drive Sync** (optional, instant auto-sync to your \`InkMD/\` folder)

> [!TIP]
> Click any **task checkbox** in the preview pane to toggle it directly in your Markdown source — even inside callouts or blockquotes!

### Highlights & Wikilinks
Use ==important highlights== to emphasize ideas, press <kbd>Ctrl</kbd>+<kbd>K</kbd> for commands, or link notes with [[inkmd-guide]].

### Math Support (KaTeX)
$$E = mc^2 \\quad \\text{and} \\quad \\sum_{i=1}^{n} i = \\frac{n(n+1)}{2}$$

### Diagram (Mermaid)
\`\`\`mermaid
flowchart LR
  Write[Write Markdown] --> Preview[Live Preview]
  Preview --> Vault[IndexedDB Vault]
  Vault <--> Drive[Google Drive Sync]
\`\`\`

### Code Syntax
\`\`\`typescript
interface User {
  id: number;
  name: string;
  role: 'admin' | 'user';
}

const user: User = {
  id: 1,
  name: "InkMD User",
  role: "admin"
};
\`\`\`

### Task List
- [x] 9 WCAG-accessible themes (4 Light + 5 Dark) with Follow System mode
- [x] CodeMirror 6 + KaTeX + Lazy Mermaid + Callouts + Safe HTML
- [ ] Connect Google Drive for instant cross-device sync

> "Simplicity is the ultimate sophistication." — Leonardo da Vinci
`;

// FIPS 180-4 SHA-256 constants (synchronous pure-JS UTF-8 SHA-256 matching Flutter's package:crypto sha256)
const SHA256_K = new Uint32Array([
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
]);

function rotr(value: number, bits: number): number {
  return (value >>> bits) | (value << (32 - bits));
}

function encodeUtf8(input: string): Uint8Array {
  return new TextEncoder().encode(input);
}

/**
 * Computes a lowercase hex UTF-8 SHA-256 digest matching Flutter's
 * `sha256.convert(utf8.encode(content)).toString()`.
 */
export function computeContentHash(content: string): string {
  const bytes = encodeUtf8(content);
  const bitLen = bytes.length * 8;
  const paddedLen = Math.ceil((bytes.length + 9) / 64) * 64;
  const padded = new Uint8Array(paddedLen);
  padded.set(bytes);
  padded[bytes.length] = 0x80;

  const view = new DataView(padded.buffer);
  const highBits = Math.floor(bitLen / 0x100000000);
  const lowBits = bitLen >>> 0;
  view.setUint32(paddedLen - 8, highBits, false);
  view.setUint32(paddedLen - 4, lowBits, false);

  let h0 = 0x6a09e667;
  let h1 = 0xbb67ae85;
  let h2 = 0x3c6ef372;
  let h3 = 0xa54ff53a;
  let h4 = 0x510e527f;
  let h5 = 0x9b05688c;
  let h6 = 0x1f83d9ab;
  let h7 = 0x5be0cd19;

  const w = new Uint32Array(64);

  for (let offset = 0; offset < paddedLen; offset += 64) {
    for (let i = 0; i < 16; i++) {
      w[i] = view.getUint32(offset + i * 4, false);
    }
    for (let i = 16; i < 64; i++) {
      const w15 = w[i - 15] ?? 0;
      const w2 = w[i - 2] ?? 0;
      const s0 = rotr(w15, 7) ^ rotr(w15, 18) ^ (w15 >>> 3);
      const s1 = rotr(w2, 17) ^ rotr(w2, 19) ^ (w2 >>> 10);
      w[i] = ((w[i - 16] ?? 0) + s0 + (w[i - 7] ?? 0) + s1) >>> 0;
    }

    let a = h0;
    let b = h1;
    let c = h2;
    let d = h3;
    let e = h4;
    let f = h5;
    let g = h6;
    let h = h7;

    for (let i = 0; i < 64; i++) {
      const s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      const ch = (e & f) ^ (~e & g);
      const temp1 = (h + s1 + ch + (SHA256_K[i] ?? 0) + (w[i] ?? 0)) >>> 0;
      const s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      const maj = (a & b) ^ (a & c) ^ (b & c);
      const temp2 = (s0 + maj) >>> 0;

      h = g;
      g = f;
      f = e;
      e = (d + temp1) >>> 0;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) >>> 0;
    }

    h0 = (h0 + a) >>> 0;
    h1 = (h1 + b) >>> 0;
    h2 = (h2 + c) >>> 0;
    h3 = (h3 + d) >>> 0;
    h4 = (h4 + e) >>> 0;
    h5 = (h5 + f) >>> 0;
    h6 = (h6 + g) >>> 0;
    h7 = (h7 + h) >>> 0;
  }

  return [h0, h1, h2, h3, h4, h5, h6, h7]
    .map((n) => n.toString(16).padStart(8, '0'))
    .join('');
}

let cachedDbPromise: Promise<IDBDatabase> | null = null;

function openDatabase(): Promise<IDBDatabase> {
  if (cachedDbPromise) return cachedDbPromise;

  cachedDbPromise = new Promise((resolve, reject) => {
    if (typeof indexedDB === 'undefined') {
      cachedDbPromise = null;
      reject(new Error('IndexedDB is unavailable in this environment'));
      return;
    }
    const req = indexedDB.open(DB_NAME, DB_VERSION);
    req.onupgradeneeded = () => {
      const db = req.result;
      if (!db.objectStoreNames.contains(STORE_NAME)) {
        db.createObjectStore(STORE_NAME, { keyPath: 'id' });
      }
    };
    req.onsuccess = () => {
      const db = req.result;
      db.onversionchange = () => {
        db.close();
        cachedDbPromise = null;
      };
      db.onclose = () => {
        cachedDbPromise = null;
      };
      resolve(db);
    };
    req.onerror = () => {
      cachedDbPromise = null;
      reject(req.error ?? new Error('Failed to open IndexedDB'));
    };
    req.onblocked = () => {
      cachedDbPromise = null;
      reject(new Error('IndexedDB open blocked by another tab'));
    };
  });

  return cachedDbPromise;
}

/** Reset cached DB handle (useful for tests or recovery). */
export function resetDatabaseCache(): void {
  if (cachedDbPromise) {
    void cachedDbPromise.then((db) => db.close()).catch(() => {});
    cachedDbPromise = null;
  }
}

export async function listAllDocumentsIncludingTombstones(): Promise<InkDocument[]> {
  const db = await openDatabase();
  return new Promise<InkDocument[]>((resolve, reject) => {
    const tx = db.transaction(STORE_NAME, 'readonly');
    const store = tx.objectStore(STORE_NAME);
    const req = store.getAll();
    req.onsuccess = () => {
      const docs = (req.result as InkDocument[]).sort(
        (a, b) => new Date(b.updatedAt).getTime() - new Date(a.updatedAt).getTime()
      );
      resolve(docs);
    };
    req.onerror = () => reject(req.error ?? new Error('Failed to read documents from IndexedDB'));
  });
}

export async function listDocuments(): Promise<InkDocument[]> {
  const all = await listAllDocumentsIncludingTombstones();
  return all.filter((d) => !d.deletedAt);
}

export async function saveDocument(doc: InkDocument): Promise<void> {
  try {
    const db = await openDatabase();
    await new Promise<void>((resolve, reject) => {
      const tx = db.transaction(STORE_NAME, 'readwrite');
      const store = tx.objectStore(STORE_NAME);
      store.put(doc);
      tx.oncomplete = () => resolve();
      tx.onerror = () => reject(tx.error ?? new Error('Failed to save document'));
    });
  } catch (err) {
    try {
      localStorage.setItem(LEGACY_STORAGE_KEY, doc.content);
    } catch {
      // Ignore quota errors
    }
    throw err;
  }
}

export async function deleteDocument(id: string): Promise<void> {
  const db = await openDatabase();
  await new Promise<void>((resolve, reject) => {
    const tx = db.transaction(STORE_NAME, 'readwrite');
    tx.objectStore(STORE_NAME).delete(id);
    tx.oncomplete = () => resolve();
    tx.onerror = () => reject(tx.error ?? new Error('Failed to delete document'));
  });
}

export function createNewDocument(title = 'untitled', content = ''): InkDocument {
  const now = new Date().toISOString();
  const id =
    typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function'
      ? crypto.randomUUID()
      : `doc-${Date.now()}-${Math.random().toString(36).slice(2, 7)}`;
  return {
    id,
    title,
    content,
    createdAt: now,
    updatedAt: now,
  };
}

/** Generates a collision-free note title like `note-1`, `note-2`, ... */
export function generateUniqueNoteTitle(existingDocs: InkDocument[], prefix = 'note'): string {
  const used = new Set(existingDocs.filter((d) => !d.deletedAt).map((d) => d.title.toLowerCase()));
  let idx = 1;
  while (used.has(`${prefix}-${idx}`)) {
    idx++;
  }
  return `${prefix}-${idx}`;
}

export async function initializeVault(): Promise<{
  docs: InkDocument[];
  tombstones: InkDocument[];
  activeId: string;
  loadError?: string;
}> {
  let allDocs: InkDocument[] = [];
  let loadError: string | undefined;

  try {
    allDocs = await listAllDocumentsIncludingTombstones();
  } catch (err) {
    loadError = err instanceof Error ? err.message : 'Unable to read IndexedDB vault';
    const legacy = localStorage.getItem(LEGACY_STORAGE_KEY);
    const fallbackDoc = createNewDocument('untitled', legacy || DEFAULT_WELCOME_MARKDOWN);
    return {
      docs: [fallbackDoc],
      tombstones: [],
      activeId: fallbackDoc.id,
      loadError,
    };
  }

  const tombstones = allDocs.filter((d) => Boolean(d.deletedAt));
  let docs = allDocs.filter((d) => !d.deletedAt);

  if (docs.length === 0) {
    const legacy = localStorage.getItem(LEGACY_STORAGE_KEY);
    const initialDoc = createNewDocument('untitled', legacy || DEFAULT_WELCOME_MARKDOWN);
    try {
      await saveDocument(initialDoc);
    } catch {
      // Fallback already handled above
    }
    docs = [initialDoc];
  }

  const savedActive = localStorage.getItem(ACTIVE_DOC_KEY);
  const firstDoc = docs[0]!;
  const activeExists = docs.some((d) => d.id === savedActive);
  const activeId = activeExists && savedActive ? savedActive : firstDoc.id;
  localStorage.setItem(ACTIVE_DOC_KEY, activeId);
  return { docs, tombstones, activeId };
}

export function setActiveDocumentId(id: string): void {
  localStorage.setItem(ACTIVE_DOC_KEY, id);
}
