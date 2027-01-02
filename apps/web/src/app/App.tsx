import React, {
  useState,
  useRef,
  useEffect,
  useMemo,
  useCallback,
  useDeferredValue,
  useSyncExternalStore,
} from 'react';
import {
  Download, FileText, ChevronRight, ChevronDown,
  ListTree, FolderOpen, Minimize2, Command,
  Printer, FileCode, LogOut, Copy, Palette, Settings, Info, Smartphone, X,
  CheckCircle2, AlertTriangle, AlertCircle
} from 'lucide-react';
import { IconBtn } from '../components/IconBtn';
import { CommandPalette, type CommandAction } from '../components/CommandPalette';
import { AlertDialog, ConfirmDialog } from '../components/InAppDialog';
import {
  getInitialTheme,
  applyTheme,
  INK_THEMES,
  getFollowSystem,
  setFollowSystem as persistFollowSystem,
  getSystemPrefersDark,
  resolveEffectiveTheme,
  type InkTheme,
} from '../core/theme';
import { INKMD_VERSION } from '../core/changelog';
import {
  getNotificationPrefs,
  saveNotificationPrefs,
  pushNotification,
  requestOsNotificationPermission,
  subscribeNotifications,
  getToasts,
  dismissNotification,
  selectDriveSyncNotification,
  type NotificationLevel,
  type NotificationPrefs,
} from '../core/notifications';
import { SettingsModal } from '../features/settings/SettingsModal';
import { AboutModal } from '../features/about/AboutModal';
import { DownloadAppModal } from '../features/promo/DownloadAppModal';
import {
  CodeMirrorEditor,
  type CodeMirrorEditorHandle,
  type CursorPosition,
} from '../features/editor/CodeMirrorEditor';
import { EditorToolbar, type ViewMode } from '../features/editor/EditorToolbar';
import { downloadFile, getWordCount, TABLE_TEMPLATE } from '../features/editor/markdownUtils';
import { MarkdownPreview } from '../features/preview/MarkdownPreview';
import type { HeadingItem } from '../features/preview/markdownExtensions';
import {
  type InkDocument,
  DEFAULT_WELCOME_MARKDOWN,
  initializeVault,
  saveDocument,
  deleteDocument,
  createNewDocument,
  generateUniqueNoteTitle,
  setActiveDocumentId,
} from '../features/vault/localStore';
import { FilesSidebar } from '../features/vault/FilesSidebar';
import { OutlineSidebar } from '../features/vault/OutlineSidebar';
import { TabBar } from '../features/vault/TabBar';
import { exportHtmlFile, copyHtmlToClipboard } from '../features/export/exportUtils';
import {
  getStoredDriveToken,
  getStoredDriveAccount,
  getPendingDriveSync,
  setPendingDriveSync,
  clearDriveToken,
  requestDriveAuth,
  runTwoWaySync,
  mergeSyncResultsDetailed,
  checkRemoteNameExists,
  renameRemoteFile,
  sanitizeDriveFilename,
  type SyncMode,
  type SyncableInkDocument,
} from '../features/sync/googleDriveSync';
import {
  DriveConnectModal,
  GoogleDriveLogo,
  type DriveSyncStatus,
} from '../features/sync/DriveConnectModal';

const MAX_LOCAL_FILE_BYTES = 5 * 1024 * 1024; // 5 MB
const AUTO_SYNC_DEBOUNCE_MS = 2500;

const TOAST_LEVEL_STYLES: Record<
  NotificationLevel,
  { border: string; icon: React.ReactNode; bar: string }
> = {
  success: {
    border: 'border-emerald-500/40',
    icon: <CheckCircle2 size={15} className="text-emerald-500 shrink-0 mt-0.5" />,
    bar: 'bg-emerald-500',
  },
  warning: {
    border: 'border-amber-500/40',
    icon: <AlertTriangle size={15} className="text-amber-500 shrink-0 mt-0.5" />,
    bar: 'bg-amber-500',
  },
  error: {
    border: 'border-red-500/45',
    icon: <AlertCircle size={15} className="text-red-500 shrink-0 mt-0.5" />,
    bar: 'bg-red-500',
  },
  info: {
    border: 'border-[var(--accent)]/40',
    icon: <Info size={15} className="text-[var(--accent)] shrink-0 mt-0.5" />,
    bar: 'bg-[var(--accent)]',
  },
};

const ActionToastHost: React.FC = () => {
  const items = useSyncExternalStore(subscribeNotifications, getToasts, getToasts);
  if (items.length === 0) return null;

  return (
    <div
      aria-live="polite"
      aria-atomic="false"
      className="no-print fixed bottom-10 right-4 z-[60] flex flex-col gap-2 w-[min(22rem,calc(100vw-2rem))] pointer-events-none"
    >
      {items.map((toast) => {
        const style = TOAST_LEVEL_STYLES[toast.level];
        return (
          <div
            key={toast.id}
            role={toast.level === 'error' ? 'alert' : 'status'}
            className={`toast-enter pointer-events-auto relative overflow-hidden rounded-lg border ${style.border} bg-[var(--bg-panel)] shadow-xl px-3.5 py-2.5 flex items-start gap-2.5 text-xs`}
          >
            <span className={`absolute left-0 top-0 bottom-0 w-1 ${style.bar}`} />
            {style.icon}
            <div className="flex-1 min-w-0">
              <div className="font-semibold text-[var(--heading-color)] leading-snug">
                {toast.title}
              </div>
              {toast.message && (
                <div className="text-[11px] text-[var(--text-secondary)] mt-0.5 leading-relaxed break-words">
                  {toast.message}
                </div>
              )}
              {toast.actionLabel && toast.onAction && (
                <button
                  type="button"
                  onClick={() => {
                    const action = toast.onAction;
                    dismissNotification(toast.id);
                    action?.();
                  }}
                  className="mt-1.5 inline-flex items-center px-2 py-0.5 rounded border border-[var(--accent)]/50 bg-[var(--selection)] text-[var(--accent)] hover:bg-[var(--bg-hover)] font-semibold text-[11px] transition-colors"
                >
                  {toast.actionLabel}
                </button>
              )}
            </div>
            <button
              type="button"
              onClick={() => dismissNotification(toast.id)}
              className="p-0.5 rounded text-[var(--text-muted)] hover:text-[var(--heading-color)] hover:bg-[var(--bg-hover)] transition-colors shrink-0"
              aria-label="Dismiss notification"
            >
              <X size={13} />
            </button>
          </div>
        );
      })}
    </div>
  );
};

async function registerBackgroundSyncTag(): Promise<void> {
  if (typeof navigator === 'undefined' || !('serviceWorker' in navigator)) return;
  try {
    const reg = await navigator.serviceWorker.ready;
    const syncMgr = (reg as ServiceWorkerRegistration & {
      sync?: { register: (tag: string) => Promise<void> };
    }).sync;
    if (syncMgr?.register) {
      await syncMgr.register('inkmd-drive-sync');
    }
  } catch {
    // Graceful fallback to online/focus listeners when Background Sync API is unavailable
  }
}

async function readSafeLocalFile(file: File): Promise<string> {
  if (file.size > MAX_LOCAL_FILE_BYTES) {
    throw new Error(`File "${file.name}" exceeds the 5 MB limit.`);
  }
  const buffer = await file.arrayBuffer();
  const bytes = new Uint8Array(buffer);
  // Reject binary files containing NUL bytes
  const sampleLen = Math.min(bytes.length, 8192);
  for (let i = 0; i < sampleLen; i++) {
    if (bytes[i] === 0) {
      throw new Error(`"${file.name}" looks like a binary file, not UTF-8 Markdown.`);
    }
  }
  return new TextDecoder('utf-8', { fatal: false }).decode(bytes);
}

const App: React.FC = () => {
  const [theme, setTheme] = useState<InkTheme>(() => getInitialTheme());
  const [followSystem, setFollowSystem] = useState<boolean>(() => getFollowSystem());
  const [documents, setDocuments] = useState<SyncableInkDocument[]>([]);
  const [openTabIds, setOpenTabIds] = useState<string[]>([]);
  const [activeDocId, setActiveDocId] = useState<string>('');
  const [titleDraft, setTitleDraft] = useState<string>('untitled');
  const [renameConflict, setRenameConflict] = useState<{
    attemptedTitle: string;
    source: 'local' | 'drive';
    existingLocalId?: string;
  } | null>(null);
  const [viewMode, setViewMode] = useState<ViewMode>(() =>
    typeof window !== 'undefined' && window.innerWidth < 768 ? 'editor' : 'split'
  );
  const [copied, setCopied] = useState(false);
  const [showFiles, setShowFiles] = useState(false);
  const [showOutline, setShowOutline] = useState(false);
  const [syncScroll, setSyncScroll] = useState(true);
  const [zenMode, setZenMode] = useState(false);
  const [paletteOpen, setPaletteOpen] = useState(false);
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [aboutOpen, setAboutOpen] = useState(false);
  const [driveModalOpen, setDriveModalOpen] = useState(false);
  const [downloadAppOpen, setDownloadAppOpen] = useState(false);
  const [confirmClearOpen, setConfirmClearOpen] = useState(false);
  const [confirmDeleteDoc, setConfirmDeleteDoc] = useState<InkDocument | null>(null);
  const [promoDismissed, setPromoDismissed] = useState<boolean>(
    () => localStorage.getItem('inkmd_promo_dismissed') === 'true'
  );
  const [exportMenuOpen, setExportMenuOpen] = useState(false);
  const [fontSize, setFontSize] = useState<number>(
    () => Number(localStorage.getItem('inkmd_font_size')) || 14
  );
  const [lineHeight, setLineHeight] = useState<number>(
    () => Number(localStorage.getItem('inkmd_line_height')) || 1.75
  );
  const [showLineNumbers, setShowLineNumbers] = useState<boolean>(
    () => localStorage.getItem('inkmd_line_numbers') !== 'false'
  );
  const [notificationPrefs, setNotificationPrefs] = useState<NotificationPrefs>(() =>
    getNotificationPrefs()
  );
  const [saveMessage, setSaveMessage] = useState<string | null>(null);
  const [cursor, setCursor] = useState<CursorPosition>({ line: 1, col: 1 });
  const [syncState, setSyncState] = useState<{
    status: DriveSyncStatus;
    message?: string;
    connected: boolean;
    email?: string;
    lastSyncedAt?: string;
  }>(() => {
    const account = getStoredDriveAccount();
    const hasToken = Boolean(getStoredDriveToken());
    const connected = account.connected || hasToken;
    const pending = getPendingDriveSync();
    return {
      status: pending && connected ? 'pending' : account.lastSyncedAt && connected ? 'synced' : 'idle',
      connected,
      email: account.email,
      lastSyncedAt: account.lastSyncedAt,
    };
  });

  const editorRef = useRef<CodeMirrorEditorHandle>(null);
  const previewRef = useRef<HTMLDivElement>(null);
  const fileInputRef = useRef<HTMLInputElement>(null);
  const titleInputRef = useRef<HTMLInputElement>(null);
  const exportContainerRef = useRef<HTMLDivElement>(null);
  const suppressPreviewScrollRef = useRef(false);
  const previewScrollTimerRef = useRef<number | null>(null);
  const diskHandlesRef = useRef<Map<string, any>>(new Map());
  const autoSaveTimersRef = useRef<Map<string, number>>(new Map());
  const autoSyncTimerRef = useRef<number | null>(null);
  const saveBannerTimerRef = useRef<number | null>(null);
  const pendingSavesRef = useRef<number>(0);
  const syncInFlightRef = useRef<boolean>(false);
  const pendingResyncRef = useRef<boolean>(false);
  const dirtyDocIdsRef = useRef<Set<string>>(new Set());
  const documentsRef = useRef<SyncableInkDocument[]>([]);
  const tombstonesRef = useRef<SyncableInkDocument[]>([]);
  const activeDocIdRef = useRef<string>('');
  const syncConnectedRef = useRef<boolean>(syncState.connected);

  documentsRef.current = documents;
  activeDocIdRef.current = activeDocId;
  syncConnectedRef.current = syncState.connected;

  useEffect(() => {
    applyTheme(theme);
  }, [theme]);

  useEffect(() => {
    document.documentElement.style.setProperty('--preview-line-height', String(lineHeight));
  }, [lineHeight]);

  // Listen to OS color-scheme changes when Follow System is enabled
  useEffect(() => {
    if (!followSystem || typeof window.matchMedia !== 'function') return;
    const mq = window.matchMedia('(prefers-color-scheme: dark)');
    const onChange = (e: MediaQueryListEvent) => {
      setTheme((prev) => resolveEffectiveTheme(prev, true, e.matches));
    };
    setTheme((prev) => resolveEffectiveTheme(prev, true, mq.matches));
    mq.addEventListener('change', onChange);
    return () => mq.removeEventListener('change', onChange);
  }, [followSystem]);

  // Listen for Service Worker updates and Background Sync messages
  useEffect(() => {
    if (typeof navigator === 'undefined' || !('serviceWorker' in navigator)) return;
    const onControllerChange = () => {
      pushNotification({
        level: 'info',
        title: 'InkMD Updated',
        message: 'A new cached version is ready and active.',
        category: 'appUpdates',
      });
    };
    const onSwMessage = (event: MessageEvent) => {
      const data = event.data as { type?: string } | undefined;
      if (data?.type === 'SYNC_PENDING' && syncConnectedRef.current && navigator.onLine) {
        void handleDriveSyncRef.current({ silent: true, mode: 'two-way' });
      }
    };
    navigator.serviceWorker.addEventListener('controllerchange', onControllerChange);
    navigator.serviceWorker.addEventListener('message', onSwMessage);
    return () => {
      navigator.serviceWorker.removeEventListener('controllerchange', onControllerChange);
      navigator.serviceWorker.removeEventListener('message', onSwMessage);
    };
  }, []);

  // Warn before closing tab if saves or syncs are still pending
  useEffect(() => {
    const onBeforeUnload = (e: BeforeUnloadEvent) => {
      if (
        autoSaveTimersRef.current.size > 0 ||
        pendingSavesRef.current > 0 ||
        syncInFlightRef.current
      ) {
        e.preventDefault();
        e.returnValue = '';
      }
    };
    window.addEventListener('beforeunload', onBeforeUnload);
    return () => window.removeEventListener('beforeunload', onBeforeUnload);
  }, []);

  // Close Export dropdown on outside pointer click or Escape
  useEffect(() => {
    if (!exportMenuOpen) return;
    const onPointerDown = (e: MouseEvent) => {
      if (
        exportContainerRef.current &&
        !exportContainerRef.current.contains(e.target as Node)
      ) {
        setExportMenuOpen(false);
      }
    };
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setExportMenuOpen(false);
    };
    document.addEventListener('mousedown', onPointerDown);
    document.addEventListener('keydown', onKeyDown);
    return () => {
      document.removeEventListener('mousedown', onPointerDown);
      document.removeEventListener('keydown', onKeyDown);
    };
  }, [exportMenuOpen]);

  const handleToggleFollowSystem = useCallback((enabled: boolean) => {
    setFollowSystem(enabled);
    persistFollowSystem(enabled);
    if (enabled) {
      setTheme((prev) => resolveEffectiveTheme(prev, true, getSystemPrefersDark()));
    }
  }, []);

  const handleChangeFontSize = useCallback((size: number) => {
    setFontSize(size);
    localStorage.setItem('inkmd_font_size', String(size));
  }, []);

  const handleChangeLineHeight = useCallback((lh: number) => {
    setLineHeight(lh);
    localStorage.setItem('inkmd_line_height', String(lh));
  }, []);

  const handleToggleLineNumbers = useCallback(() => {
    setShowLineNumbers((prev) => {
      const next = !prev;
      localStorage.setItem('inkmd_line_numbers', String(next));
      return next;
    });
  }, []);

  const handleChangeNotificationPrefs = useCallback((prefs: NotificationPrefs) => {
    setNotificationPrefs(prefs);
    saveNotificationPrefs(prefs);
  }, []);

  const handleRequestOsAlerts = useCallback(async () => {
    const permission = await requestOsNotificationPermission();
    if (permission === 'granted') {
      const next = { ...notificationPrefs, osAlerts: true };
      setNotificationPrefs(next);
      saveNotificationPrefs(next);
      pushNotification({
        level: 'success',
        title: 'OS Alerts Enabled',
        message: 'Background notifications will appear when this tab is hidden.',
        category: 'general',
      });
    } else if (permission === 'denied') {
      pushNotification({
        level: 'warning',
        title: 'Permission Blocked',
        message: 'Allow notifications in your browser site settings to enable OS alerts.',
        category: 'general',
      });
    } else {
      pushNotification({
        level: 'warning',
        title: 'Not Supported',
        message: 'This browser does not support Web Notification alerts.',
        category: 'general',
      });
    }
  }, [notificationPrefs]);

  const cycleTheme = useCallback(() => {
    setTheme((prev) => {
      const idx = INK_THEMES.findIndex((t) => t.id === prev);
      return (INK_THEMES[(idx + 1) % INK_THEMES.length] ?? INK_THEMES[0]!).id;
    });
  }, []);

  useEffect(() => {
    void initializeVault().then(({ docs, tombstones, activeId, loadError }) => {
      setDocuments(docs);
      documentsRef.current = docs;
      tombstonesRef.current = tombstones;
      setActiveDocId(activeId);
      activeDocIdRef.current = activeId;
      setOpenTabIds([activeId]);
      if (loadError) {
        pushNotification({
          level: 'error',
          title: 'IndexedDB Read Error',
          message: `${loadError}. Showing fallback note without overwriting your stored vault.`,
          category: 'general',
          durationMs: 7000,
        });
      }
    });
  }, []);

  const activeDoc = useMemo(
    () => documents.find((d) => d.id === activeDocId) ?? documents[0],
    [documents, activeDocId]
  );

  const openTabs = useMemo(
    () =>
      openTabIds
        .map((id) => documents.find((d) => d.id === id))
        .filter((d): d is InkDocument => Boolean(d)),
    [openTabIds, documents]
  );

  const markdown = activeDoc?.content ?? '';
  const deferredMarkdown = useDeferredValue(markdown);
  const filename = activeDoc?.title ?? 'untitled';

  useEffect(() => {
    setTitleDraft(filename);
  }, [activeDoc?.id, filename]);

  const showSaveFeedback = useCallback((msg: string) => {
    setSaveMessage(msg);
    if (saveBannerTimerRef.current !== null) {
      window.clearTimeout(saveBannerTimerRef.current);
    }
    saveBannerTimerRef.current = window.setTimeout(() => {
      setSaveMessage(null);
      saveBannerTimerRef.current = null;
    }, 2400);
  }, []);

  const handleDriveSyncRef = useRef<
    (opts?: { silent?: boolean; mode?: SyncMode }) => Promise<void>
  >(async () => {});

  const scheduleAutoDriveSync = useCallback((docId?: string) => {
    if (docId) {
      dirtyDocIdsRef.current.add(docId);
    }
    if (!syncConnectedRef.current) return;
    setPendingDriveSync(true);
    setSyncState((s) =>
      s.status === 'syncing' ? s : { ...s, status: 'pending', message: 'Pending Drive sync…' }
    );
    if (autoSyncTimerRef.current !== null) {
      window.clearTimeout(autoSyncTimerRef.current);
    }
    autoSyncTimerRef.current = window.setTimeout(() => {
      autoSyncTimerRef.current = null;
      if (typeof navigator !== 'undefined' && !navigator.onLine) {
        void registerBackgroundSyncTag();
        setSyncState((s) => ({
          ...s,
          status: 'pending',
          message: 'Offline — queued for Drive sync',
        }));
        return;
      }
      void handleDriveSyncRef.current({ silent: true, mode: 'push-only' });
    }, AUTO_SYNC_DEBOUNCE_MS);
  }, []);

  const persistDocument = useCallback(
    async (docToSave: SyncableInkDocument, manual = false) => {
      pendingSavesRef.current++;
      let wroteToDisk = false;
      try {
        await saveDocument(docToSave);
        const diskHandle = diskHandlesRef.current.get(docToSave.id);
        if (diskHandle) {
          try {
            const writable = await diskHandle.createWritable();
            await writable.write(docToSave.content);
            await writable.close();
            wroteToDisk = true;
          } catch {
            if (manual) {
              downloadFile(docToSave.content, docToSave.title || 'inkmd');
            }
          }
        }
        if (manual || wroteToDisk) {
          showSaveFeedback(wroteToDisk ? 'Saved to disk' : 'Saved');
        }
        if (syncConnectedRef.current) {
          scheduleAutoDriveSync(docToSave.id);
        }
      } catch (err) {
        pushNotification({
          level: 'error',
          title: 'Save Failed',
          message: err instanceof Error ? err.message : 'Unable to save note locally.',
          category: 'general',
        });
      } finally {
        pendingSavesRef.current = Math.max(0, pendingSavesRef.current - 1);
      }
    },
    [showSaveFeedback, scheduleAutoDriveSync]
  );

  const handleDriveSync = useCallback(
    async (opts?: { silent?: boolean; mode?: SyncMode }) => {
      const silent = opts?.silent ?? false;
      const mode: SyncMode = opts?.mode ?? (silent ? 'push-only' : 'two-way');
      const clientId = import.meta.env.VITE_GOOGLE_CLIENT_ID;
      if (!clientId) {
        if (!silent) {
          setSyncState({
            status: 'error',
            message: 'Set VITE_GOOGLE_CLIENT_ID in .env (see docs/GOOGLE_DRIVE_SETUP.md)',
            connected: false,
          });
          pushNotification({
            level: 'warning',
            title: 'Google Drive Not Configured',
            message: 'Set VITE_GOOGLE_CLIENT_ID in apps/web/.env to enable Drive sync.',
            category: 'driveSync',
          });
        }
        return;
      }

      if (syncInFlightRef.current) {
        pendingResyncRef.current = true;
        return;
      }

      if (typeof navigator !== 'undefined' && !navigator.onLine) {
        setPendingDriveSync(true);
        void registerBackgroundSyncTag();
        setSyncState((s) => ({
          ...s,
          status: 'pending',
          message: 'Offline — queued for reconnect sync',
        }));
        return;
      }

      const notifyAuthExpired = () => {
        setPendingDriveSync(true);
        setSyncState((s) => ({
          ...s,
          status: 'pending',
          message: 'Session expired — click Reconnect to resume',
        }));
        const spec = selectDriveSyncNotification({
          interactive: !silent,
          authExpired: true,
        });
        if (spec) {
          pushNotification({
            ...spec,
            category: 'driveSync',
            onAction: () => {
              void handleDriveSyncRef.current({ silent: false, mode: 'two-way' });
            },
          });
        }
      };

      syncInFlightRef.current = true;
      let shouldFollowUpPush = false;
      try {
        setSyncState((s) => ({
          ...s,
          status: 'syncing',
          message: mode === 'push-only' ? 'Saving to Google Drive…' : 'Syncing with Google Drive…',
        }));

        let token = getStoredDriveToken();
        let email = getStoredDriveAccount().email;

        if (!token) {
          if (silent) {
            try {
              const renewed = await requestDriveAuth(clientId, {
                silent: true,
                loginHint: email,
              });
              token = renewed.token;
              email = renewed.email ?? email;
            } catch {
              notifyAuthExpired();
              return;
            }
          } else {
            const auth = await requestDriveAuth(clientId, { loginHint: email });
            token = auth.token;
            email = auth.email ?? email;
          }
        }

        const capturedDirtyIds = new Set(dirtyDocIdsRef.current);
        const targetDocIds =
          mode === 'push-only' && capturedDirtyIds.size > 0 ? capturedDirtyIds : undefined;
        const snapshotDocs = [...documentsRef.current, ...tombstonesRef.current];
        let result;
        try {
          result = await runTwoWaySync(token, snapshotDocs, { mode, targetDocIds });
        } catch (err) {
          if (err instanceof Error && err.message === 'AUTH_EXPIRED') {
            if (silent) {
              notifyAuthExpired();
              return;
            }
            const refreshed = await requestDriveAuth(clientId, { loginHint: email });
            token = refreshed.token;
            email = refreshed.email ?? email;
            result = await runTwoWaySync(token, snapshotDocs, { mode, targetDocIds });
          } else {
            throw err;
          }
        }

        // Purge synced tombstones from IDB
        for (const purgedId of result.purgedTombstoneIds) {
          await deleteDocument(purgedId).catch(() => {});
          dirtyDocIdsRef.current.delete(purgedId);
        }
        const purgedSet = new Set(result.purgedTombstoneIds);
        tombstonesRef.current = tombstonesRef.current.filter((t) => !purgedSet.has(t.id));

        // Merge sync output safely without clobbering mid-sync local edits or un-uploaded metadata
        const pulledSet = new Set(result.pulledDocIds);
        const currentBeforeMerge = documentsRef.current;
        const { mergedDocs, safeToApplyActiveIds, hasMidSyncEdits } = mergeSyncResultsDetailed(
          currentBeforeMerge,
          snapshotDocs,
          result.updatedDocs,
          { purgedTombstoneIds: result.purgedTombstoneIds, pulledDocIds: pulledSet }
        );

        // Extra active-editor safety guard: never overwrite the currently active dirty tab buffer
        const activeId = activeDocIdRef.current;
        const finalDocs = mergedDocs.map((doc) => {
          if (
            doc.id === activeId &&
            pulledSet.has(doc.id) &&
            !safeToApplyActiveIds.has(doc.id)
          ) {
            const liveActive = currentBeforeMerge.find((d) => d.id === activeId);
            if (liveActive) {
              return {
                ...doc,
                content: liveActive.content,
                title: liveActive.title,
                pendingDriveSync: true,
              };
            }
          }
          return doc;
        });

        documentsRef.current = finalDocs;
        setDocuments(finalDocs);

        for (const doc of finalDocs) {
          if (doc.pendingDriveSync) {
            dirtyDocIdsRef.current.add(doc.id);
          } else if (capturedDirtyIds.has(doc.id) || mode === 'two-way') {
            dirtyDocIdsRef.current.delete(doc.id);
          }
          await saveDocument(doc).catch(() => {});
        }

        const stillPending =
          hasMidSyncEdits ||
          dirtyDocIdsRef.current.size > 0 ||
          pendingResyncRef.current;
        if (stillPending) {
          shouldFollowUpPush = true;
          setPendingDriveSync(true);
          setSyncState({
            status: 'pending',
            message: 'Pending Drive sync…',
            connected: true,
            email: email ?? getStoredDriveAccount().email,
            lastSyncedAt: result.lastSyncedAt,
          });
        } else {
          setPendingDriveSync(false);
          setSyncState({
            status: 'synced',
            message: result.summary,
            connected: true,
            email: email ?? getStoredDriveAccount().email,
            lastSyncedAt: result.lastSyncedAt,
          });
        }

        // Quiet / smart notification tiers: zero toast for routine background push
        const toastSpec = selectDriveSyncNotification({
          interactive: !silent,
          conflicts: result.conflicts,
          pulled: result.pulledCount,
          summary: result.summary,
        });
        if (toastSpec) {
          const firstConflictId = result.conflictCopyIds[0];
          pushNotification({
            ...toastSpec,
            category: 'driveSync',
            onAction:
              toastSpec.actionLabel === 'Open Copy' && firstConflictId
                ? () => {
                    setActiveDocId(firstConflictId);
                    activeDocIdRef.current = firstConflictId;
                    setActiveDocumentId(firstConflictId);
                    setOpenTabIds((prev) =>
                      prev.includes(firstConflictId) ? prev : [...prev, firstConflictId]
                    );
                  }
                : undefined,
          });
        }
      } catch (err) {
        const msg = err instanceof Error ? err.message : 'Drive sync failed';
        const account = getStoredDriveAccount();
        setSyncState({
          status: 'error',
          message: msg,
          connected: account.connected || Boolean(getStoredDriveToken()),
          email: account.email,
          lastSyncedAt: account.lastSyncedAt,
        });
        const errorSpec = selectDriveSyncNotification({
          interactive: !silent,
          errorMessage: msg,
        });
        if (errorSpec) {
          pushNotification({
            ...errorSpec,
            category: 'driveSync',
          });
        }
      } finally {
        syncInFlightRef.current = false;
        if (pendingResyncRef.current || shouldFollowUpPush) {
          pendingResyncRef.current = false;
          scheduleAutoDriveSync();
        }
      }
    },
    [scheduleAutoDriveSync]
  );

  handleDriveSyncRef.current = handleDriveSync;

  // Flush pending offline Drive sync on reconnect / window focus (two-way)
  useEffect(() => {
    const flushIfPending = () => {
      if (syncConnectedRef.current && getPendingDriveSync() && navigator.onLine) {
        void handleDriveSyncRef.current({ silent: true, mode: 'two-way' });
      }
    };
    window.addEventListener('online', flushIfPending);
    window.addEventListener('focus', flushIfPending);
    return () => {
      window.removeEventListener('online', flushIfPending);
      window.removeEventListener('focus', flushIfPending);
    };
  }, []);

  const handleSaveActiveDoc = useCallback(async () => {
    const current = documentsRef.current.find((d) => d.id === activeDocIdRef.current);
    if (!current) return;
    const existingTimer = autoSaveTimersRef.current.get(current.id);
    if (existingTimer !== undefined) {
      window.clearTimeout(existingTimer);
      autoSaveTimersRef.current.delete(current.id);
    }
    await persistDocument(current, true);
  }, [persistDocument]);

  // React 19 concurrent-safe doc updater with per-document auto-save timer Map
  const updateActiveDoc = useCallback(
    (patch: Partial<InkDocument>) => {
      const targetId = activeDocIdRef.current;
      if (!targetId) return;
      const current = documentsRef.current.find((d) => d.id === targetId);
      if (!current) return;

      const updated: SyncableInkDocument = {
        ...current,
        ...patch,
        updatedAt: new Date().toISOString(),
        pendingDriveSync: syncConnectedRef.current ? true : current.pendingDriveSync,
      };
      if (syncConnectedRef.current) {
        dirtyDocIdsRef.current.add(targetId);
      }

      const nextList = documentsRef.current.map((doc) =>
        doc.id === targetId ? updated : doc
      );
      documentsRef.current = nextList;
      setDocuments(nextList);

      const prevTimer = autoSaveTimersRef.current.get(targetId);
      if (prevTimer !== undefined) {
        window.clearTimeout(prevTimer);
      }
      const timerId = window.setTimeout(() => {
        autoSaveTimersRef.current.delete(targetId);
        void persistDocument(updated, false);
      }, 300);
      autoSaveTimersRef.current.set(targetId, timerId);
    },
    [persistDocument]
  );

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'k') {
        e.preventDefault();
        setPaletteOpen((prev) => !prev);
      } else if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 's') {
        e.preventDefault();
        void handleSaveActiveDoc();
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [handleSaveActiveDoc]);

  const handleSelectDoc = useCallback((id: string) => {
    setActiveDocId(id);
    activeDocIdRef.current = id;
    setActiveDocumentId(id);
    setOpenTabIds((prev) => (prev.includes(id) ? prev : [...prev, id]));
  }, []);

  // Pure tab close: no side effects inside state updaters
  const handleCloseTab = useCallback(
    (id: string) => {
      const nextTabs = openTabIds.filter((t) => t !== id);
      setOpenTabIds(nextTabs);
      if (id === activeDocId && nextTabs.length > 0) {
        const nextActive = nextTabs[nextTabs.length - 1]!;
        setActiveDocId(nextActive);
        activeDocIdRef.current = nextActive;
        setActiveDocumentId(nextActive);
      }
    },
    [openTabIds, activeDocId]
  );

  const handleCreateDoc = useCallback(async () => {
    const uniqueTitle = generateUniqueNoteTitle(documentsRef.current, 'note');
    const newDoc = createNewDocument(uniqueTitle, '# New Note\n\n');
    await saveDocument(newDoc).catch(() => {});
    const next = [newDoc, ...documentsRef.current];
    documentsRef.current = next;
    setDocuments(next);
    handleSelectDoc(newDoc.id);
    scheduleAutoDriveSync(newDoc.id);
  }, [handleSelectDoc, scheduleAutoDriveSync]);

  const handleRestoreWelcomeNote = useCallback(async () => {
    const welcomeDoc = createNewDocument('inkmd-guide', DEFAULT_WELCOME_MARKDOWN);
    await saveDocument(welcomeDoc).catch(() => {});
    const next = [welcomeDoc, ...documentsRef.current];
    documentsRef.current = next;
    setDocuments(next);
    handleSelectDoc(welcomeDoc.id);
  }, [handleSelectDoc]);

  const handleRenameDoc = useCallback(
    async (id: string, nextTitle: string) => {
      const cleanTitle = nextTitle.trim().replace(/\.md$/i, '') || 'untitled';
      const existing = documentsRef.current.find((d) => d.id === id);
      if (!existing) return;

      const targetNorm = sanitizeDriveFilename(cleanTitle).toLowerCase();
      const currentNorm = sanitizeDriveFilename(existing.title).toLowerCase();
      if (cleanTitle === existing.title) {
        if (activeDocIdRef.current === id) setTitleDraft(existing.title);
        return;
      }

      // 1. Check local vault first for duplicate filename
      const localMatch =
        targetNorm !== currentNorm
          ? documentsRef.current.find(
              (d) =>
                d.id !== id &&
                !d.deletedAt &&
                sanitizeDriveFilename(d.title).toLowerCase() === targetNorm
            )
          : undefined;
      if (localMatch) {
        setTitleDraft(existing.title);
        setRenameConflict({
          attemptedTitle: cleanTitle,
          source: 'local',
          existingLocalId: localMatch.id,
        });
        return;
      }

      // 2. When signed in & online, check Google Drive InkMD/ folder for duplicate filename
      const token = getStoredDriveToken();
      if (
        targetNorm !== currentNorm &&
        syncConnectedRef.current &&
        token &&
        typeof navigator !== 'undefined' &&
        navigator.onLine
      ) {
        try {
          const remoteConflict = await checkRemoteNameExists(
            token,
            cleanTitle,
            existing.driveFileId
          );
          if (remoteConflict) {
            setTitleDraft(existing.title);
            setRenameConflict({
              attemptedTitle: cleanTitle,
              source: 'drive',
            });
            return;
          }
        } catch (err) {
          if (err instanceof Error && err.message === 'AUTH_EXPIRED') {
            setPendingDriveSync(true);
            setSyncState((s) => ({
              ...s,
              status: 'pending',
              message: 'Session expired — click Reconnect to resume',
            }));
          }
        }
      }

      // 3. Name is unique — apply rename locally and update linked Drive file metadata
      const updated: SyncableInkDocument = {
        ...existing,
        title: cleanTitle,
        updatedAt: new Date().toISOString(),
        pendingDriveSync: Boolean(existing.driveFileId || syncConnectedRef.current),
      };
      await saveDocument(updated).catch(() => {});
      const next = documentsRef.current.map((d) => (d.id === id ? updated : d));
      documentsRef.current = next;
      setDocuments(next);
      if (activeDocIdRef.current === id) {
        setTitleDraft(cleanTitle);
      }

      if (
        existing.driveFileId &&
        token &&
        typeof navigator !== 'undefined' &&
        navigator.onLine
      ) {
        try {
          const renamed = await renameRemoteFile(token, existing.driveFileId, cleanTitle);
          if (renamed) {
            const cleared: SyncableInkDocument = { ...updated, pendingDriveSync: false };
            await saveDocument(cleared).catch(() => {});
            const afterRemote = documentsRef.current.map((d) => (d.id === id ? cleared : d));
            documentsRef.current = afterRemote;
            setDocuments(afterRemote);
            return;
          }
        } catch (err) {
          if (err instanceof Error && err.message === 'AUTH_EXPIRED') {
            setPendingDriveSync(true);
          }
        }
      }

      scheduleAutoDriveSync(id);
    },
    [scheduleAutoDriveSync]
  );

  const handleDeleteDoc = useCallback(
    async (id: string) => {
      const pendingTimer = autoSaveTimersRef.current.get(id);
      if (pendingTimer !== undefined) {
        window.clearTimeout(pendingTimer);
        autoSaveTimersRef.current.delete(id);
      }
      diskHandlesRef.current.delete(id);
      editorRef.current?.evictDocState(id);

      const target = documentsRef.current.find((d) => d.id === id);
      if (target?.driveFileId) {
        const tombstone: InkDocument = {
          ...target,
          deletedAt: new Date().toISOString(),
          updatedAt: new Date().toISOString(),
        };
        tombstonesRef.current = [...tombstonesRef.current, tombstone];
        await saveDocument(tombstone).catch(() => {});
        scheduleAutoDriveSync(id);
      } else {
        await deleteDocument(id).catch(() => {});
      }

      const remaining = documentsRef.current.filter((d) => d.id !== id);
      if (remaining.length === 0) {
        const fallback = createNewDocument('untitled', '# Untitled\n\n');
        await saveDocument(fallback).catch(() => {});
        documentsRef.current = [fallback];
        setDocuments([fallback]);
        setOpenTabIds([fallback.id]);
        setActiveDocId(fallback.id);
        activeDocIdRef.current = fallback.id;
        setActiveDocumentId(fallback.id);
        return;
      }
      documentsRef.current = remaining;
      setDocuments(remaining);
      const filteredTabs = openTabIds.filter((t) => t !== id);
      const firstRemaining = remaining[0]!;
      const nextTabs = filteredTabs.length > 0 ? filteredTabs : [firstRemaining.id];
      setOpenTabIds(nextTabs);
      if (activeDocId === id) {
        setActiveDocId(firstRemaining.id);
        activeDocIdRef.current = firstRemaining.id;
        setActiveDocumentId(firstRemaining.id);
      }
    },
    [openTabIds, activeDocId, scheduleAutoDriveSync]
  );

  const importFileObject = useCallback(
    async (file: File) => {
      try {
        const content = await readSafeLocalFile(file);
        const doc = createNewDocument(file.name.replace(/\.(md|markdown|mkd|mdx|txt)$/i, ''), content);
        await saveDocument(doc).catch(() => {});
        const next = [doc, ...documentsRef.current];
        documentsRef.current = next;
        setDocuments(next);
        handleSelectDoc(doc.id);
        showSaveFeedback(`Opened ${file.name}`);
      } catch (err) {
        pushNotification({
          level: 'error',
          title: 'Cannot Open File',
          message: err instanceof Error ? err.message : 'Unsupported or unreadable file.',
          category: 'general',
        });
      }
    },
    [handleSelectDoc, showSaveFeedback]
  );

  const handleOpenDiskFile = useCallback(async () => {
    const showOpenFilePicker = (window as unknown as { showOpenFilePicker?: Function })
      .showOpenFilePicker;
    if (typeof showOpenFilePicker === 'function') {
      try {
        const [handle] = await showOpenFilePicker({
          types: [
            {
              description: 'Markdown Files',
              accept: { 'text/markdown': ['.md', '.markdown', '.mkd', '.mdx', '.txt'] },
            },
          ],
        });
        if (!handle) return;
        const file: File = await handle.getFile();
        const content = await readSafeLocalFile(file);
        const doc = createNewDocument(
          file.name.replace(/\.(md|markdown|mkd|mdx|txt)$/i, ''),
          content
        );
        diskHandlesRef.current.set(doc.id, handle);
        await saveDocument(doc).catch(() => {});
        const next = [doc, ...documentsRef.current];
        documentsRef.current = next;
        setDocuments(next);
        handleSelectDoc(doc.id);
        showSaveFeedback(`Opened ${file.name}`);
        return;
      } catch (err) {
        // User explicitly cancelled the picker — do NOT open a second fallback picker
        if (err instanceof DOMException && err.name === 'AbortError') {
          return;
        }
        if (err instanceof Error && (err.message.includes('5 MB') || err.message.includes('binary'))) {
          pushNotification({
            level: 'error',
            title: 'Cannot Open File',
            message: err.message,
            category: 'general',
          });
          return;
        }
        // Only fall through to <input type="file"> when API failed unexpectedly / unsupported
      }
    }
    fileInputRef.current?.click();
  }, [handleSelectDoc, showSaveFeedback]);

  const handleOpenWikilink = useCallback(
    (target: string) => {
      const normalized = target.trim().replace(/\.md$/i, '').toLowerCase();
      const match = documentsRef.current.find(
        (d) => d.title.trim().replace(/\.md$/i, '').toLowerCase() === normalized
      );
      if (match) {
        handleSelectDoc(match.id);
      } else {
        pushNotification({
          level: 'info',
          title: 'Note Not Found',
          message: `No vault note matches "[[${target}]]".`,
          category: 'general',
        });
      }
    },
    [handleSelectDoc]
  );

  const handleSelectHeading = useCallback((heading: HeadingItem) => {
    editorRef.current?.scrollToLine(heading.line);
    const target = previewRef.current?.querySelector(`#${CSS.escape(heading.slug)}`);
    target?.scrollIntoView({ behavior: 'smooth', block: 'start' });
  }, []);

  const handleEditorScrollRatio = useCallback(
    (ratio: number) => {
      if (!syncScroll || !previewRef.current) return;
      const el = previewRef.current;
      const max = el.scrollHeight - el.clientHeight;
      if (max <= 0) return;
      suppressPreviewScrollRef.current = true;
      el.scrollTop = ratio * max;
      if (previewScrollTimerRef.current !== null) {
        window.clearTimeout(previewScrollTimerRef.current);
      }
      previewScrollTimerRef.current = window.setTimeout(() => {
        suppressPreviewScrollRef.current = false;
        previewScrollTimerRef.current = null;
      }, 80);
    },
    [syncScroll]
  );

  const handlePreviewScroll = useCallback(() => {
    if (!syncScroll || suppressPreviewScrollRef.current || !previewRef.current) return;
    const el = previewRef.current;
    const max = el.scrollHeight - el.clientHeight;
    if (max > 0) {
      editorRef.current?.setScrollRatio(el.scrollTop / max);
    }
  }, [syncScroll]);

  const handlePreviewUpdateMarkdown = useCallback(
    (updated: string) => updateActiveDoc({ content: updated }),
    [updateActiveDoc]
  );

  const handleDisconnectDrive = useCallback(() => {
    if (autoSyncTimerRef.current !== null) {
      window.clearTimeout(autoSyncTimerRef.current);
      autoSyncTimerRef.current = null;
    }
    clearDriveToken(true);
    setSyncState({
      status: 'idle',
      connected: false,
      message: 'Disconnected Google Drive',
    });
    pushNotification({
      level: 'info',
      title: 'Google Drive Disconnected',
      message: 'Your local IndexedDB notes remain safe offline.',
      category: 'driveSync',
    });
  }, []);

  // Compute word count on deferred text to avoid heavy regex work on every keystroke
  const wordCount = useMemo(() => getWordCount(deferredMarkdown), [deferredMarkdown]);
  const readTimeMin = Math.max(1, Math.ceil(wordCount / 200));

  const commandActions: CommandAction[] = useMemo(
    () => [
      { id: 'theme-cycle', category: 'Theme', label: `Cycle Color Theme (${INK_THEMES.length} Palettes)`, run: cycleTheme },
      ...INK_THEMES.map((t) => ({
        id: `theme-${t.id}`,
        category: 'Theme',
        label: `Switch Theme: ${t.label}`,
        run: () => setTheme(t.id),
      })),
      { id: 'open-settings', category: 'App', label: 'Open Settings', run: () => setSettingsOpen(true) },
      { id: 'open-about', category: 'App', label: 'About InkMD', run: () => setAboutOpen(true) },
      { id: 'restore-guide', category: 'Vault', label: 'Load Sample Welcome Guide Note', run: () => { void handleRestoreWelcomeNote(); } },
      { id: 'new-note', category: 'Vault', label: 'Create New Note Tab', run: () => { void handleCreateDoc(); } },
      {
        id: 'delete-note',
        category: 'Vault',
        label: 'Delete Current Note',
        run: () => {
          if (activeDoc) setConfirmDeleteDoc(activeDoc);
        },
      },
      { id: 'toggle-vault', category: 'View', label: showFiles ? 'Hide Vault Sidebar' : 'Show Vault Sidebar', run: () => setShowFiles((v) => !v) },
      { id: 'toggle-outline', category: 'View', label: showOutline ? 'Hide Outline Sidebar' : 'Show Outline Sidebar', run: () => setShowOutline((v) => !v) },
      { id: 'mode-split', category: 'View', label: 'Switch to Split View', run: () => setViewMode('split') },
      { id: 'mode-editor', category: 'View', label: 'Switch to Editor Only', run: () => setViewMode('editor') },
      { id: 'mode-preview', category: 'View', label: 'Switch to Preview Only', run: () => setViewMode('preview') },
      { id: 'toggle-zen', category: 'View', label: zenMode ? 'Exit Zen Mode' : 'Enter Zen Mode', run: () => setZenMode((v) => !v) },
      { id: 'open-disk', category: 'File', label: 'Open Local .md File...', run: () => { void handleOpenDiskFile(); } },
      { id: 'save-note', category: 'File', label: 'Save Current Note', shortcut: 'Ctrl+S', run: () => { void handleSaveActiveDoc(); } },
      { id: 'get-app', category: 'App', label: 'Download Native Desktop / Android App', run: () => setDownloadAppOpen(true) },
      { id: 'export-md', category: 'Export', label: 'Export Markdown (.md)', run: () => downloadFile(markdown, filename || 'inkmd') },
      { id: 'export-html', category: 'Export', label: 'Export Styled HTML (.html)', run: () => exportHtmlFile(filename, previewRef.current) },
      { id: 'copy-html', category: 'Export', label: 'Copy Rendered HTML', run: () => { void copyHtmlToClipboard(previewRef.current); } },
      { id: 'export-pdf', category: 'Export', label: 'Print / Save as PDF', run: () => window.print() },
      { id: 'sync-drive', category: 'Cloud', label: 'Sync with Google Drive', run: () => { void handleDriveSync({ silent: false, mode: 'two-way' }); } },
      { id: 'insert-table', category: 'Insert', label: 'Insert Markdown Table', run: () => editorRef.current?.insertSyntax(TABLE_TEMPLATE) },
      { id: 'insert-callout', category: 'Insert', label: 'Insert Note Callout', run: () => editorRef.current?.insertSyntax('\n> [!NOTE]\n> ', '', 'Important context.') },
      { id: 'insert-mermaid', category: 'Insert', label: 'Insert Mermaid Flowchart', run: () => editorRef.current?.insertSyntax('\n```mermaid\nflowchart LR\n  A[Start] --> B[Finish]\n```\n') },
    ],
    [
      cycleTheme,
      handleRestoreWelcomeNote,
      handleCreateDoc,
      handleOpenDiskFile,
      handleSaveActiveDoc,
      handleDriveSync,
      activeDoc,
      showFiles,
      showOutline,
      zenMode,
      markdown,
      filename,
    ]
  );

  const driveBadgeLabel =
    syncState.status === 'syncing'
      ? 'Syncing…'
      : syncState.status === 'synced'
      ? 'Synced'
      : syncState.status === 'pending'
      ? 'Pending'
      : syncState.status === 'error'
      ? 'Error'
      : 'Drive';

  const driveButtonClasses =
    syncState.status === 'synced'
      ? 'bg-emerald-500/10 border-emerald-500/40 text-emerald-600'
      : syncState.status === 'error'
      ? 'bg-red-500/10 border-red-500/40 text-red-500'
      : syncState.status === 'pending'
      ? 'bg-amber-500/10 border-amber-500/40 text-amber-600'
      : syncState.connected
      ? 'bg-[var(--bg-body)] border-[var(--accent)] text-[var(--accent)] hover:bg-[var(--bg-hover)]'
      : 'bg-[var(--bg-body)] border-[var(--border-color)] text-[var(--text-primary)] hover:bg-[var(--bg-hover)]';

  return (
    <div
      onDragOver={(e) => e.preventDefault()}
      onDrop={(e) => {
        e.preventDefault();
        const file = e.dataTransfer.files?.[0];
        if (file) void importFileObject(file);
      }}
      className="flex flex-col h-screen overflow-hidden bg-[var(--bg-body)] text-[var(--text-primary)] font-sans selection:bg-[var(--selection)]"
    >
      <input
        ref={fileInputRef}
        type="file"
        accept=".md,.markdown,.mkd,.mdx,.txt"
        className="hidden"
        onChange={(e) => {
          const file = e.target.files?.[0];
          if (file) void importFileObject(file);
          e.target.value = '';
        }}
      />

      {!zenMode && (
        <header className="no-print flex-none h-14 bg-[var(--bg-panel)] border-b border-[var(--border-color)] flex items-center justify-between px-2 sm:px-4 gap-1 sm:gap-2 z-20">
          <div className="flex items-center gap-1 sm:gap-2 shrink-0">
            <IconBtn onClick={() => setShowFiles((v) => !v)} icon={<FolderOpen size={17} />} label="Toggle Vault Sidebar" active={showFiles} />
            <IconBtn onClick={() => setShowOutline((v) => !v)} icon={<ListTree size={17} />} label="Toggle Outline Sidebar" active={showOutline} className="hidden sm:flex" />
            <img src="/logo.svg" alt="InkMD Logo" className="w-7 h-7 rounded ml-0.5 sm:ml-1" />
            <div className="flex flex-col justify-center">
              <h1 className="font-bold text-[var(--heading-color)] text-xs sm:text-sm tracking-wide leading-none">
                INK<span className="text-[var(--accent)]">MD</span>
              </h1>
              <span className="hidden sm:inline text-[10px] text-[var(--text-muted)] font-mono mt-0.5">v{INKMD_VERSION}</span>
            </div>
          </div>

          <div className="flex items-center gap-1.5 bg-[var(--bg-body)] border border-[var(--border-color)] rounded px-2 sm:px-3 py-1.5 focus-within:border-[var(--accent)] transition-colors mx-0.5 sm:mx-2 min-w-0 flex-1 sm:flex-none max-w-[140px] sm:max-w-xs">
            <FileText size={13} className="text-[var(--text-muted)] shrink-0 hidden sm:block" />
            <input
              ref={titleInputRef}
              type="text"
              value={titleDraft}
              onChange={(e) => setTitleDraft(e.target.value)}
              onBlur={() => {
                if (activeDoc && titleDraft.trim() !== activeDoc.title) {
                  void handleRenameDoc(activeDoc.id, titleDraft);
                } else if (activeDoc) {
                  setTitleDraft(activeDoc.title);
                }
              }}
              onKeyDown={(e) => {
                if (e.key === 'Enter') {
                  e.preventDefault();
                  e.currentTarget.blur();
                } else if (e.key === 'Escape') {
                  e.preventDefault();
                  if (activeDoc) setTitleDraft(activeDoc.title);
                  e.currentTarget.blur();
                }
              }}
              className="bg-transparent border-none outline-none text-xs text-[var(--text-primary)] min-w-0 w-full sm:w-32 font-mono"
              placeholder="filename"
              spellCheck={false}
            />
            <span className="text-[11px] sm:text-xs text-[var(--text-muted)] font-mono select-none shrink-0">.md</span>
          </div>

          <div className="flex items-center gap-1 sm:gap-2 shrink-0">
            <div className="hidden lg:flex items-center text-xs text-[var(--text-muted)] gap-3 mr-1 font-mono">
              <span>{wordCount} w</span>
              <span>{deferredMarkdown.length} ch</span>
              <span>~{readTimeMin}m</span>
            </div>

            <button
              type="button"
              onClick={() => setDownloadAppOpen(true)}
              className="hidden sm:flex items-center gap-1.5 px-2.5 py-1.5 rounded text-xs font-medium border border-[var(--accent)]/40 bg-[var(--accent)]/10 text-[var(--accent)] hover:bg-[var(--accent)]/15 transition-colors"
              title="Download InkMD for Linux, Windows & Android"
            >
              <Smartphone size={13} />
              <span>Get App</span>
            </button>

            <IconBtn
              onClick={cycleTheme}
              icon={<Palette size={16} />}
              label={`Theme: ${INK_THEMES.find((t) => t.id === theme)?.label ?? 'Paper Light'} (Click to switch)`}
              className="hidden sm:flex"
            />

            <IconBtn
              onClick={() => setSettingsOpen(true)}
              icon={<Settings size={16} />}
              label="Settings"
            />

            <IconBtn
              onClick={() => setAboutOpen(true)}
              icon={<Info size={16} />}
              label="About InkMD"
            />

            <button
              type="button"
              onClick={() => setPaletteOpen(true)}
              className="hidden md:flex items-center gap-1.5 bg-[var(--bg-body)] border border-[var(--border-color)] hover:border-[var(--accent)] px-2.5 py-1.5 rounded text-xs text-[var(--text-secondary)] hover:text-[var(--heading-color)] transition-colors"
              title="Command Palette (Ctrl+K)"
            >
              <Command size={13} className="text-[var(--accent)]" />
              <span className="font-mono text-[11px]">Ctrl+K</span>
            </button>

            <div className="flex items-center">
              <button
                type="button"
                onClick={() => setDriveModalOpen(true)}
                className={`flex items-center gap-1.5 px-2 sm:px-2.5 py-1.5 rounded text-xs font-medium border transition-colors ${driveButtonClasses}`}
                title={syncState.message || syncState.email || 'Two-Way Sync with Google Drive'}
              >
                <GoogleDriveLogo size={14} />
                <span className="hidden sm:inline font-mono text-[11px]">{driveBadgeLabel}</span>
              </button>
              {syncState.connected && (
                <button
                  type="button"
                  onClick={handleDisconnectDrive}
                  className="ml-1 p-1.5 rounded text-[var(--text-muted)] hover:text-red-500 hover:bg-[var(--bg-hover)]"
                  title="Disconnect Google Drive"
                  aria-label="Disconnect Google Drive"
                >
                  <LogOut size={13} />
                </button>
              )}
            </div>

            <div className="relative" ref={exportContainerRef}>
              <button
                type="button"
                aria-expanded={exportMenuOpen}
                aria-haspopup="menu"
                onClick={() => setExportMenuOpen((v) => !v)}
                className="flex items-center gap-1 sm:gap-1.5 bg-[var(--accent)] hover:bg-[var(--accent-hover)] text-white px-2.5 sm:px-3.5 py-1.5 rounded-[4px] text-xs font-semibold tracking-wide transition-all shadow-sm"
              >
                <Download size={14} strokeWidth={2.5} />
                <span className="hidden sm:inline">EXPORT</span>
                <ChevronDown size={12} />
              </button>

              {exportMenuOpen && (
                <div
                  role="menu"
                  className="absolute right-0 mt-1.5 w-48 rounded-md border border-[var(--border-color)] bg-[var(--bg-panel)] shadow-xl py-1 z-30"
                >
                  <button role="menuitem" type="button" onClick={() => { downloadFile(markdown, filename || 'inkmd'); setExportMenuOpen(false); }} className="w-full px-3 py-2 text-left text-xs hover:bg-[var(--bg-hover)] hover:text-[var(--accent)] flex items-center gap-2">
                    <FileText size={13} /> Download Markdown (.md)
                  </button>
                  <button role="menuitem" type="button" onClick={() => { exportHtmlFile(filename, previewRef.current); setExportMenuOpen(false); }} className="w-full px-3 py-2 text-left text-xs hover:bg-[var(--bg-hover)] hover:text-[var(--accent)] flex items-center gap-2">
                    <FileCode size={13} /> Export HTML (.html)
                  </button>
                  <button role="menuitem" type="button" onClick={() => { void copyHtmlToClipboard(previewRef.current); setExportMenuOpen(false); }} className="w-full px-3 py-2 text-left text-xs hover:bg-[var(--bg-hover)] hover:text-[var(--accent)] flex items-center gap-2">
                    <Copy size={13} /> Copy Rendered HTML
                  </button>
                  <button role="menuitem" type="button" onClick={() => { setExportMenuOpen(false); window.print(); }} className="w-full px-3 py-2 text-left text-xs hover:bg-[var(--bg-hover)] hover:text-[var(--accent)] flex items-center gap-2">
                    <Printer size={13} /> Print / Save as PDF
                  </button>
                </div>
              )}
            </div>
          </div>
        </header>
      )}

      {!zenMode && (
        <TabBar
          openTabs={openTabs}
          activeDocId={activeDoc?.id ?? ''}
          onSelectTab={handleSelectDoc}
          onCloseTab={handleCloseTab}
          onCreateTab={() => { void handleCreateDoc(); }}
        />
      )}

      {!zenMode && (
        <EditorToolbar
          editorRef={editorRef}
          viewMode={viewMode}
          onChangeViewMode={setViewMode}
          syncScroll={syncScroll}
          onToggleSyncScroll={() => setSyncScroll((v) => !v)}
          copied={copied}
          onCopy={async () => {
            await navigator.clipboard.writeText(markdown);
            setCopied(true);
            window.setTimeout(() => setCopied(false), 2000);
          }}
          onClear={() => setConfirmClearOpen(true)}
          onEnterZen={() => setZenMode(true)}
        />
      )}

      {!zenMode && !promoDismissed && (
        <div className="no-print flex-none bg-[var(--bg-panel)] border-b border-[var(--border-color)] px-3 sm:px-4 py-1.5 flex items-center justify-between gap-3 text-xs">
          <div className="flex items-center gap-2 min-w-0">
            <span className="px-1.5 py-0.5 rounded bg-[var(--accent)]/15 text-[var(--accent)] font-mono text-[10px] font-semibold shrink-0">
              NATIVE APP
            </span>
            <span className="text-[var(--text-secondary)] truncate">
              Want offline desktop &amp; mobile `.md` file editing with OS file associations? Download <strong className="text-[var(--heading-color)]">InkMD {INKMD_VERSION}</strong> for Linux, Windows &amp; Android.
            </span>
          </div>
          <div className="flex items-center gap-2 shrink-0">
            <button
              type="button"
              onClick={() => setDownloadAppOpen(true)}
              className="px-2.5 py-1 rounded bg-[var(--accent)] hover:bg-[var(--accent-hover)] text-white font-semibold text-[11px] transition-colors"
            >
              Download App
            </button>
            <button
              type="button"
              onClick={() => {
                setPromoDismissed(true);
                localStorage.setItem('inkmd_promo_dismissed', 'true');
              }}
              className="p-1 rounded text-[var(--text-muted)] hover:text-[var(--heading-color)] hover:bg-[var(--bg-hover)]"
              title="Dismiss"
              aria-label="Dismiss native app banner"
            >
              <X size={13} />
            </button>
          </div>
        </div>
      )}

      <div className="flex-1 flex overflow-hidden relative">
        {zenMode && (
          <button
            type="button"
            onClick={() => setZenMode(false)}
            className="no-print absolute top-3 right-3 z-30 p-2 rounded bg-[var(--bg-panel)] border border-[var(--border-color)] text-[var(--text-secondary)] hover:text-[var(--heading-color)]"
            title="Exit Zen Mode"
            aria-label="Exit Zen Mode"
          >
            <Minimize2 size={16} />
          </button>
        )}

        {showFiles && !zenMode && (
          <FilesSidebar
            documents={documents}
            activeDocId={activeDoc?.id ?? ''}
            onSelect={handleSelectDoc}
            onCreate={() => { void handleCreateDoc(); }}
            onRename={(id, next) => { void handleRenameDoc(id, next); }}
            onDelete={(id) => { void handleDeleteDoc(id); }}
            onOpenDiskFile={() => { void handleOpenDiskFile(); }}
            onClose={() => setShowFiles(false)}
          />
        )}

        {showOutline && !zenMode && (
          <OutlineSidebar
            markdown={deferredMarkdown}
            onSelectHeading={handleSelectHeading}
            onClose={() => setShowOutline(false)}
          />
        )}

        {viewMode !== 'preview' && (
          <section className="no-print flex-1 flex flex-col bg-[var(--bg-body)] relative min-w-0 min-h-0 overflow-hidden">
            <div className="hidden md:block absolute top-0 right-4 bg-[var(--bg-panel)] border border-t-0 border-[var(--border-color)] px-2 py-0.5 rounded-b text-[10px] font-mono text-[var(--text-muted)] uppercase tracking-widest z-10 pointer-events-none">
              Markdown Input (type / for commands)
            </div>
            <CodeMirrorEditor
              ref={editorRef}
              docId={activeDoc?.id ?? 'default'}
              value={markdown}
              theme={theme}
              fontSize={fontSize}
              lineHeight={lineHeight}
              showLineNumbers={showLineNumbers}
              onChange={(val) => updateActiveDoc({ content: val })}
              onCursorChange={setCursor}
              onScrollRatioChange={handleEditorScrollRatio}
            />
          </section>
        )}

        {viewMode === 'split' && (
          <div className="no-print w-px bg-[var(--border-color)] flex-none z-10" />
        )}

        {viewMode !== 'editor' && (
          <section className="print-only-preview flex-1 flex flex-col bg-[var(--bg-panel)] relative min-w-0 min-h-0 overflow-hidden">
            <div className="hidden md:block no-print absolute top-0 right-4 bg-[var(--bg-hover)] border border-t-0 border-[var(--border-color)] px-2 py-0.5 rounded-b text-[10px] font-mono text-[var(--text-muted)] uppercase tracking-widest z-10 pointer-events-none">
              Preview Output
            </div>
            <MarkdownPreview
              markdown={deferredMarkdown}
              previewRef={previewRef}
              lineHeight={lineHeight}
              onScroll={handlePreviewScroll}
              onUpdateMarkdown={handlePreviewUpdateMarkdown}
              onOpenWikilink={handleOpenWikilink}
            />
          </section>
        )}
      </div>

      {!zenMode && (
        <footer className="no-print flex-none h-8 bg-[var(--bg-panel)] border-t border-[var(--border-color)] flex items-center justify-between px-4 text-[11px] text-[var(--text-muted)] font-mono">
          <div className="flex items-center gap-4 min-w-0">
            <span className="shrink-0">Ln {cursor.line}, Col {cursor.col}</span>
            <span className="hidden sm:inline shrink-0">UTF-8</span>
            {saveMessage && (
              <span className="text-emerald-500 shrink-0">{saveMessage}</span>
            )}
            {syncState.message && (
              <span
                className={`truncate ${
                  syncState.status === 'error'
                    ? 'text-red-500'
                    : syncState.status === 'synced'
                    ? 'text-emerald-500'
                    : syncState.status === 'pending'
                    ? 'text-amber-500'
                    : 'text-[var(--accent)]'
                }`}
              >
                {syncState.message}
              </span>
            )}
          </div>
          <div className="flex items-center gap-2 sm:gap-3 opacity-75 hover:opacity-100 transition-opacity shrink-0">
            <div className="hidden md:flex items-center gap-2 text-[10px]">
              <a href="/privacy" className="hover:text-[var(--accent)] hover:underline transition-colors">
                Privacy Policy
              </a>
              <span aria-hidden="true">·</span>
              <a href="/terms" className="hover:text-[var(--accent)] hover:underline transition-colors">
                Terms
              </a>
              <span aria-hidden="true">·</span>
              <a href="/dmca" className="hover:text-[var(--accent)] hover:underline transition-colors">
                DMCA
              </a>
            </div>
            <div className="flex items-center gap-1">
              <a href="https://github.com/Crystal-Studio-Labs" target="_blank" rel="noopener noreferrer" className="hover:text-[var(--heading-color)] transition-colors">
                Crystal Studio Labs
              </a>
              <ChevronRight size={10} />
              <a href="https://sahooshuvranshu.is-a.dev" target="_blank" rel="noopener noreferrer" className="text-[var(--accent)] hover:underline">
                Shuvranshu
              </a>
            </div>
          </div>
        </footer>
      )}

      <ActionToastHost />

      <AlertDialog
        isOpen={renameConflict !== null}
        title="Name Already Exists"
        message={
          renameConflict
            ? `"${renameConflict.attemptedTitle}.md" already exists in ${
                renameConflict.source === 'drive'
                  ? 'Google Drive'
                  : 'your local vault'
              }. Please choose a different name.`
            : ''
        }
        primaryLabel="Change Name"
        cancelLabel="Cancel"
        secondaryLabel={renameConflict?.existingLocalId ? 'Open Existing' : undefined}
        onSecondary={
          renameConflict?.existingLocalId
            ? () => {
                const targetId = renameConflict.existingLocalId!;
                setRenameConflict(null);
                handleSelectDoc(targetId);
              }
            : undefined
        }
        onPrimary={() => {
          setRenameConflict(null);
          window.setTimeout(() => {
            titleInputRef.current?.focus();
            titleInputRef.current?.select();
          }, 0);
        }}
        onCancel={() => setRenameConflict(null)}
      />

      <ConfirmDialog
        isOpen={confirmClearOpen}
        title="Clear Editor"
        message="Clear all content in this note? You can still undo with Ctrl+Z."
        confirmLabel="Clear"
        destructive
        onConfirm={() => {
          updateActiveDoc({ content: '' });
          setConfirmClearOpen(false);
          editorRef.current?.focus();
        }}
        onCancel={() => setConfirmClearOpen(false)}
      />

      <ConfirmDialog
        isOpen={confirmDeleteDoc !== null}
        title="Delete Note"
        message={`Delete "${confirmDeleteDoc?.title || 'untitled'}.md" from your vault?`}
        confirmLabel="Delete"
        destructive
        onConfirm={() => {
          if (confirmDeleteDoc) {
            void handleDeleteDoc(confirmDeleteDoc.id);
          }
          setConfirmDeleteDoc(null);
        }}
        onCancel={() => setConfirmDeleteDoc(null)}
      />

      <CommandPalette isOpen={paletteOpen} onClose={() => setPaletteOpen(false)} actions={commandActions} />
      <SettingsModal
        isOpen={settingsOpen}
        theme={theme}
        followSystem={followSystem}
        fontSize={fontSize}
        lineHeight={lineHeight}
        showLineNumbers={showLineNumbers}
        syncScroll={syncScroll}
        docCount={documents.length}
        driveConnected={syncState.connected}
        notificationPrefs={notificationPrefs}
        onClose={() => setSettingsOpen(false)}
        onChangeTheme={setTheme}
        onToggleFollowSystem={handleToggleFollowSystem}
        onChangeFontSize={handleChangeFontSize}
        onChangeLineHeight={handleChangeLineHeight}
        onToggleLineNumbers={handleToggleLineNumbers}
        onToggleSyncScroll={() => setSyncScroll((v) => !v)}
        onChangeNotificationPrefs={handleChangeNotificationPrefs}
        onRequestOsAlerts={() => { void handleRequestOsAlerts(); }}
        onRestoreWelcomeNote={() => { void handleRestoreWelcomeNote(); }}
        onOpenDriveSync={() => setDriveModalOpen(true)}
      />
      <DownloadAppModal
        isOpen={downloadAppOpen}
        onClose={() => setDownloadAppOpen(false)}
      />
      <AboutModal
        isOpen={aboutOpen}
        docCount={documents.length}
        onClose={() => setAboutOpen(false)}
      />
      <DriveConnectModal
        isOpen={driveModalOpen}
        connected={syncState.connected}
        syncStatus={syncState.status}
        email={syncState.email}
        lastSyncedAt={syncState.lastSyncedAt}
        autoSyncEnabled={syncState.connected}
        message={syncState.message}
        hasClientId={Boolean(import.meta.env.VITE_GOOGLE_CLIENT_ID)}
        onClose={() => setDriveModalOpen(false)}
        onSync={() => { void handleDriveSync({ silent: false, mode: 'two-way' }); }}
        onDisconnect={handleDisconnectDrive}
      />
    </div>
  );
};

export default App;
