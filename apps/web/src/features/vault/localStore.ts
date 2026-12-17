export interface InkDocument {
  id: string;
  title: string;
  content: string;
  createdAt: string;
  updatedAt: string;
  driveFileId?: string;
  lastSyncedAt?: string;
  syncedHash?: string;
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
- 👁️ **Live Preview** with synchronized scrolling
- ⌘K **Command Palette** for instant actions
- ☁️ **Google Drive Sync** (optional, user-owned \`InkMD/\` folder)

> [!TIP]
> Click any task checkbox in the preview pane to toggle it directly in your Markdown source!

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
- [x] Crisp multi-theme workspace (\`Paper Light\` default + 5 dark palettes)
- [x] CodeMirror 6 + KaTeX + Lazy Mermaid + Callouts
- [ ] Connect Google Drive for cross-device sync

> "Simplicity is the ultimate sophistication." — Leonardo da Vinci
`;

export function computeContentHash(content: string): string {
  // Fast deterministic FNV-1a 32-bit hash for local change detection
  let hash = 0x811c9dc5;
  for (let i = 0; i < content.length; i++) {
    hash ^= content.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193);
  }
  return (hash >>> 0).toString(16).padStart(8, '0');
}

function openDatabase(): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    const req = indexedDB.open(DB_NAME, DB_VERSION);
    req.onupgradeneeded = () => {
      const db = req.result;
      if (!db.objectStoreNames.contains(STORE_NAME)) {
        db.createObjectStore(STORE_NAME, { keyPath: 'id' });
      }
    };
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
}

export async function listDocuments(): Promise<InkDocument[]> {
  try {
    const db = await openDatabase();
    return await new Promise<InkDocument[]>((resolve, reject) => {
      const tx = db.transaction(STORE_NAME, 'readonly');
      const store = tx.objectStore(STORE_NAME);
      const req = store.getAll();
      req.onsuccess = () => {
        const docs = (req.result as InkDocument[]).sort(
          (a, b) => new Date(b.updatedAt).getTime() - new Date(a.updatedAt).getTime()
        );
        resolve(docs);
      };
      req.onerror = () => reject(req.error);
    });
  } catch {
    return [];
  }
}

export async function saveDocument(doc: InkDocument): Promise<void> {
  try {
    const db = await openDatabase();
    await new Promise<void>((resolve, reject) => {
      const tx = db.transaction(STORE_NAME, 'readwrite');
      const store = tx.objectStore(STORE_NAME);
      store.put(doc);
      tx.oncomplete = () => resolve();
      tx.onerror = () => reject(tx.error);
    });
  } catch {
    localStorage.setItem(LEGACY_STORAGE_KEY, doc.content);
  }
}

export async function deleteDocument(id: string): Promise<void> {
  try {
    const db = await openDatabase();
    await new Promise<void>((resolve, reject) => {
      const tx = db.transaction(STORE_NAME, 'readwrite');
      tx.objectStore(STORE_NAME).delete(id);
      tx.oncomplete = () => resolve();
      tx.onerror = () => reject(tx.error);
    });
  } catch {
    // Ignore IDB failure
  }
}

export function createNewDocument(title = 'untitled', content = ''): InkDocument {
  const now = new Date().toISOString();
  return {
    id: crypto.randomUUID ? crypto.randomUUID() : `doc-${Date.now()}-${Math.random().toString(36).slice(2, 7)}`,
    title,
    content,
    createdAt: now,
    updatedAt: now,
  };
}

export async function initializeVault(): Promise<{ docs: InkDocument[]; activeId: string }> {
  let docs = await listDocuments();
  if (docs.length === 0) {
    const legacy = localStorage.getItem(LEGACY_STORAGE_KEY);
    const initialDoc = createNewDocument('untitled', legacy || DEFAULT_WELCOME_MARKDOWN);
    await saveDocument(initialDoc);
    docs = [initialDoc];
  }
  const savedActive = localStorage.getItem(ACTIVE_DOC_KEY);
  const activeExists = docs.some((d) => d.id === savedActive);
  const activeId = activeExists && savedActive ? savedActive : docs[0].id;
  localStorage.setItem(ACTIVE_DOC_KEY, activeId);
  return { docs, activeId };
}

export function setActiveDocumentId(id: string): void {
  localStorage.setItem(ACTIVE_DOC_KEY, id);
}
