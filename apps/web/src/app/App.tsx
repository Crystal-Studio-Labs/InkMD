import React, { useState, useRef, useEffect, useMemo, useCallback, useDeferredValue } from 'react';
import {
  Download, FileText, ChevronRight, ChevronDown,
  ListTree, FolderOpen, Minimize2, Cloud, Command,
  Printer, FileCode, LogOut, Copy, Palette, Settings, Info, Save
} from 'lucide-react';
import { IconBtn } from '../components/IconBtn';
import { CommandPalette, type CommandAction } from '../components/CommandPalette';
import { getInitialTheme, applyTheme, INK_THEMES, type InkTheme } from '../core/theme';
import { INKMD_VERSION } from '../core/changelog';
import { SettingsModal } from '../features/settings/SettingsModal';
import { AboutModal } from '../features/about/AboutModal';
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
  setActiveDocumentId,
} from '../features/vault/localStore';
import { FilesSidebar } from '../features/vault/FilesSidebar';
import { OutlineSidebar } from '../features/vault/OutlineSidebar';
import { TabBar } from '../features/vault/TabBar';
import { exportHtmlFile, copyHtmlToClipboard } from '../features/export/exportUtils';
import {
  getStoredDriveToken,
  clearDriveToken,
  requestDriveAuth,
  runTwoWaySync,
} from '../features/sync/googleDriveSync';
import { DriveConnectModal } from '../features/sync/DriveConnectModal';

const App: React.FC = () => {
  const [theme, setTheme] = useState<InkTheme>(() => getInitialTheme());
  const [documents, setDocuments] = useState<InkDocument[]>([]);
  const [openTabIds, setOpenTabIds] = useState<string[]>([]);
  const [activeDocId, setActiveDocId] = useState<string>('');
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
  const [exportMenuOpen, setExportMenuOpen] = useState(false);
  const [fontSize, setFontSize] = useState<number>(() => Number(localStorage.getItem('inkmd_font_size')) || 14);
  const [showLineNumbers, setShowLineNumbers] = useState<boolean>(
    () => localStorage.getItem('inkmd_line_numbers') !== 'false'
  );
  const [autoSave, setAutoSave] = useState<boolean>(
    () => localStorage.getItem('inkmd_auto_save') !== 'false'
  );
  const [dirtyDocIds, setDirtyDocIds] = useState<Set<string>>(() => new Set());
  const [saveMessage, setSaveMessage] = useState<string | null>(null);
  const [cursor, setCursor] = useState<CursorPosition>({ line: 1, col: 1 });
  const [syncState, setSyncState] = useState<{
    status: 'idle' | 'syncing' | 'synced' | 'error';
    message?: string;
    connected: boolean;
  }>({ status: 'idle', connected: Boolean(getStoredDriveToken()) });

  const editorRef = useRef<CodeMirrorEditorHandle>(null);
  const previewRef = useRef<HTMLDivElement>(null);
  const fileInputRef = useRef<HTMLInputElement>(null);
  const suppressPreviewScrollRef = useRef(false);
  const diskHandlesRef = useRef<Map<string, any>>(new Map());
  const autoSaveTimerRef = useRef<number | null>(null);
  const saveBannerTimerRef = useRef<number | null>(null);

  useEffect(() => {
    applyTheme(theme);
  }, [theme]);

  const handleChangeFontSize = (size: number) => {
    setFontSize(size);
    localStorage.setItem('inkmd_font_size', String(size));
  };

  const handleToggleLineNumbers = () => {
    setShowLineNumbers((prev) => {
      const next = !prev;
      localStorage.setItem('inkmd_line_numbers', String(next));
      return next;
    });
  };

  const cycleTheme = () => {
    const idx = INK_THEMES.findIndex((t) => t.id === theme);
    const next = INK_THEMES[(idx + 1) % INK_THEMES.length];
    setTheme(next.id);
  };

  useEffect(() => {
    initializeVault().then(({ docs, activeId }) => {
      setDocuments(docs);
      setActiveDocId(activeId);
      setOpenTabIds([activeId]);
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

  const showSaveFeedback = useCallback((msg: string) => {
    setSaveMessage(msg);
    if (saveBannerTimerRef.current !== null) {
      window.clearTimeout(saveBannerTimerRef.current);
    }
    saveBannerTimerRef.current = window.setTimeout(() => {
      setSaveMessage(null);
    }, 2400);
  }, []);

  const persistDocument = useCallback(
    async (docToSave: InkDocument, manual = false) => {
      await saveDocument(docToSave);
      let wroteToDisk = false;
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
      setDirtyDocIds((prev) => {
        if (!prev.has(docToSave.id)) return prev;
        const next = new Set(prev);
        next.delete(docToSave.id);
        return next;
      });
      if (manual || wroteToDisk) {
        showSaveFeedback(wroteToDisk ? 'Saved to disk' : 'Saved');
      }
    },
    [showSaveFeedback]
  );

  const handleSaveActiveDoc = useCallback(async () => {
    if (!activeDoc) return;
    if (autoSaveTimerRef.current !== null) {
      window.clearTimeout(autoSaveTimerRef.current);
      autoSaveTimerRef.current = null;
    }
    await persistDocument(activeDoc, true);
  }, [activeDoc, persistDocument]);

  const handleToggleAutoSave = useCallback(() => {
    setAutoSave((prev) => {
      const next = !prev;
      localStorage.setItem('inkmd_auto_save', String(next));
      if (next && activeDoc) {
        void persistDocument(activeDoc, false);
      }
      return next;
    });
  }, [activeDoc, persistDocument]);

  const updateActiveDoc = useCallback(
    (patch: Partial<InkDocument>) => {
      let nextUpdated: InkDocument | null = null;
      setDocuments((prev) =>
        prev.map((doc) => {
          if (doc.id !== activeDocId) return doc;
          const updated: InkDocument = {
            ...doc,
            ...patch,
            updatedAt: new Date().toISOString(),
          };
          nextUpdated = updated;
          return updated;
        })
      );
      setDirtyDocIds((prev) => {
        const next = new Set(prev);
        next.add(activeDocId);
        return next;
      });
      if (autoSave && nextUpdated) {
        const docSnapshot = nextUpdated;
        if (autoSaveTimerRef.current !== null) {
          window.clearTimeout(autoSaveTimerRef.current);
        }
        autoSaveTimerRef.current = window.setTimeout(() => {
          void persistDocument(docSnapshot, false);
        }, 300);
      }
    },
    [activeDocId, autoSave, persistDocument]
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

  const handleSelectDoc = (id: string) => {
    setActiveDocId(id);
    setActiveDocumentId(id);
    setOpenTabIds((prev) => (prev.includes(id) ? prev : [...prev, id]));
  };

  const handleCloseTab = (id: string) => {
    setOpenTabIds((prev) => {
      const next = prev.filter((t) => t !== id);
      if (id === activeDocId && next.length > 0) {
        setActiveDocId(next[next.length - 1]);
        setActiveDocumentId(next[next.length - 1]);
      }
      return next;
    });
  };

  const handleCreateDoc = async () => {
    const newDoc = createNewDocument(`note-${documents.length + 1}`, '# New Note\n\n');
    await saveDocument(newDoc);
    setDocuments((prev) => [newDoc, ...prev]);
    handleSelectDoc(newDoc.id);
  };

  const handleRestoreWelcomeNote = async () => {
    const welcomeDoc = createNewDocument('inkmd-guide', DEFAULT_WELCOME_MARKDOWN);
    await saveDocument(welcomeDoc);
    setDocuments((prev) => [welcomeDoc, ...prev]);
    handleSelectDoc(welcomeDoc.id);
  };

  const handleRenameDoc = async (id: string, nextTitle: string) => {
    const cleanTitle = nextTitle.trim().replace(/\.md$/i, '') || 'untitled';
    const existing = documents.find((d) => d.id === id);
    if (!existing) return;
    const updated: InkDocument = {
      ...existing,
      title: cleanTitle,
      updatedAt: new Date().toISOString(),
    };
    await saveDocument(updated);
    setDocuments((prev) => prev.map((d) => (d.id === id ? updated : d)));
  };

  const handleDeleteDoc = async (id: string) => {
    await deleteDocument(id);
    const remaining = documents.filter((d) => d.id !== id);
    if (remaining.length === 0) {
      const fallback = createNewDocument('untitled', '# Untitled\n\n');
      await saveDocument(fallback);
      setDocuments([fallback]);
      setOpenTabIds([fallback.id]);
      setActiveDocId(fallback.id);
      setActiveDocumentId(fallback.id);
      return;
    }
    setDocuments(remaining);
    setOpenTabIds((prev) => {
      const filtered = prev.filter((t) => t !== id);
      return filtered.length > 0 ? filtered : [remaining[0].id];
    });
    if (activeDocId === id && remaining[0]) {
      setActiveDocId(remaining[0].id);
      setActiveDocumentId(remaining[0].id);
    }
  };

  const handleOpenDiskFile = async () => {
    const showOpenFilePicker = (window as any).showOpenFilePicker;
    if (showOpenFilePicker) {
      try {
        const [handle] = await showOpenFilePicker({
          types: [{ description: 'Markdown Files', accept: { 'text/markdown': ['.md', '.markdown', '.txt'] } }],
        });
        const file = await handle.getFile();
        const content = await file.text();
        const doc = createNewDocument(file.name.replace(/\.(md|markdown|txt)$/i, ''), content);
        diskHandlesRef.current.set(doc.id, handle);
        await saveDocument(doc);
        setDocuments((prev) => [doc, ...prev]);
        handleSelectDoc(doc.id);
        showSaveFeedback(`Opened ${file.name}`);
        return;
      } catch {
        // Cancelled
      }
    }
    fileInputRef.current?.click();
  };

  const importFileObject = async (file: File) => {
    const content = await file.text();
    const doc = createNewDocument(file.name.replace(/\.(md|markdown|txt)$/i, ''), content);
    await saveDocument(doc);
    setDocuments((prev) => [doc, ...prev]);
    handleSelectDoc(doc.id);
  };

  const handleDriveSync = async () => {
    const clientId = import.meta.env.VITE_GOOGLE_CLIENT_ID;
    if (!clientId) {
      setSyncState({
        status: 'error',
        message: 'Set VITE_GOOGLE_CLIENT_ID in .env (see docs/GOOGLE_DRIVE_SETUP.md)',
        connected: false,
      });
      setTimeout(() => setSyncState((s) => ({ ...s, status: 'idle' })), 4000);
      return;
    }

    try {
      setSyncState((s) => ({ ...s, status: 'syncing', message: 'Syncing with Google Drive...' }));
      let token = getStoredDriveToken();
      if (!token) {
        token = await requestDriveAuth(clientId);
      }

      let result;
      try {
        result = await runTwoWaySync(token, documents);
      } catch (err) {
        if (err instanceof Error && err.message === 'AUTH_EXPIRED') {
          token = await requestDriveAuth(clientId);
          result = await runTwoWaySync(token, documents);
        } else {
          throw err;
        }
      }

      for (const doc of result.updatedDocs) {
        await saveDocument(doc);
      }
      setDocuments(result.updatedDocs);
      setSyncState({ status: 'synced', message: result.summary, connected: true });
      setTimeout(() => setSyncState((s) => ({ ...s, status: 'idle' })), 3500);
    } catch (err) {
      setSyncState({
        status: 'error',
        message: err instanceof Error ? err.message : 'Drive sync failed',
        connected: Boolean(getStoredDriveToken()),
      });
      setTimeout(() => setSyncState((s) => ({ ...s, status: 'idle' })), 4000);
    }
  };

  const handleSelectHeading = (heading: HeadingItem) => {
    editorRef.current?.scrollToLine(heading.line);
    const target = previewRef.current?.querySelector(`#${CSS.escape(heading.slug)}`);
    target?.scrollIntoView({ behavior: 'smooth', block: 'start' });
  };

  const handleEditorScrollRatio = useCallback(
    (ratio: number) => {
      if (!syncScroll || !previewRef.current) return;
      const el = previewRef.current;
      const max = el.scrollHeight - el.clientHeight;
      if (max <= 0) return;
      suppressPreviewScrollRef.current = true;
      el.scrollTop = ratio * max;
      window.setTimeout(() => {
        suppressPreviewScrollRef.current = false;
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

  const wordCount = getWordCount(markdown);
  const readTimeMin = Math.max(1, Math.ceil(wordCount / 200));

  const commandActions: CommandAction[] = useMemo(
    () => [
      { id: 'theme-cycle', category: 'Theme', label: 'Cycle Color Theme (6 Palettes)', run: cycleTheme },
      ...INK_THEMES.map((t) => ({
        id: `theme-${t.id}`,
        category: 'Theme',
        label: `Switch Theme: ${t.label}`,
        run: () => setTheme(t.id),
      })),
      { id: 'open-settings', category: 'App', label: 'Open Settings', run: () => setSettingsOpen(true) },
      { id: 'open-about', category: 'App', label: 'About InkMD', run: () => setAboutOpen(true) },
      { id: 'restore-guide', category: 'Vault', label: 'Load Sample Welcome Guide Note', run: handleRestoreWelcomeNote },
      { id: 'new-note', category: 'Vault', label: 'Create New Note Tab', run: handleCreateDoc },
      { id: 'delete-note', category: 'Vault', label: 'Delete Current Note', run: () => { if (activeDoc && window.confirm(`Delete "${activeDoc.title || 'untitled'}.md"?`)) handleDeleteDoc(activeDoc.id); } },
      { id: 'toggle-vault', category: 'View', label: showFiles ? 'Hide Vault Sidebar' : 'Show Vault Sidebar', run: () => setShowFiles((v) => !v) },
      { id: 'toggle-outline', category: 'View', label: showOutline ? 'Hide Outline Sidebar' : 'Show Outline Sidebar', run: () => setShowOutline((v) => !v) },
      { id: 'mode-split', category: 'View', label: 'Switch to Split View', run: () => setViewMode('split') },
      { id: 'mode-editor', category: 'View', label: 'Switch to Editor Only', run: () => setViewMode('editor') },
      { id: 'mode-preview', category: 'View', label: 'Switch to Preview Only', run: () => setViewMode('preview') },
      { id: 'toggle-zen', category: 'View', label: zenMode ? 'Exit Zen Mode' : 'Enter Zen Mode', run: () => setZenMode((v) => !v) },
      { id: 'open-disk', category: 'File', label: 'Open Local .md File...', run: handleOpenDiskFile },
      { id: 'save-note', category: 'File', label: 'Save Current Note', shortcut: 'Ctrl+S', run: () => { void handleSaveActiveDoc(); } },
      { id: 'toggle-autosave', category: 'File', label: autoSave ? 'Disable Auto-Save' : 'Enable Auto-Save', run: handleToggleAutoSave },
      { id: 'export-md', category: 'Export', label: 'Export Markdown (.md)', run: () => downloadFile(markdown, filename || 'inkmd') },
      { id: 'export-html', category: 'Export', label: 'Export Styled HTML (.html)', run: () => exportHtmlFile(filename, previewRef.current) },
      { id: 'copy-html', category: 'Export', label: 'Copy Rendered HTML', run: () => copyHtmlToClipboard(previewRef.current) },
      { id: 'export-pdf', category: 'Export', label: 'Print / Save as PDF', run: () => window.print() },
      { id: 'sync-drive', category: 'Cloud', label: 'Sync with Google Drive', run: handleDriveSync },
      { id: 'insert-table', category: 'Insert', label: 'Insert Markdown Table', run: () => editorRef.current?.insertSyntax(TABLE_TEMPLATE) },
      { id: 'insert-callout', category: 'Insert', label: 'Insert Note Callout', run: () => editorRef.current?.insertSyntax('\n> [!NOTE]\n> ', '', 'Important context.') },
      { id: 'insert-mermaid', category: 'Insert', label: 'Insert Mermaid Flowchart', run: () => editorRef.current?.insertSyntax('\n```mermaid\nflowchart LR\n  A[Start] --> B[Finish]\n```\n') },
    ],
    [theme, showFiles, showOutline, zenMode, markdown, filename, documents.length]
  );

  return (
    <div
      onDragOver={(e) => e.preventDefault()}
      onDrop={(e) => {
        e.preventDefault();
        const file = e.dataTransfer.files?.[0];
        if (file) importFileObject(file);
      }}
      className="flex flex-col h-screen overflow-hidden bg-[var(--bg-body)] text-[var(--text-primary)] font-sans selection:bg-[var(--selection)]"
    >
      <input
        ref={fileInputRef}
        type="file"
        accept=".md,.markdown,.txt"
        className="hidden"
        onChange={(e) => {
          const file = e.target.files?.[0];
          if (file) importFileObject(file);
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
              type="text"
              value={filename}
              onChange={(e) => updateActiveDoc({ title: e.target.value })}
              className="bg-transparent border-none outline-none text-xs text-[var(--text-primary)] min-w-0 w-full sm:w-32 font-mono"
              placeholder="filename"
              spellCheck={false}
            />
            <span className="text-[11px] sm:text-xs text-[var(--text-muted)] font-mono select-none shrink-0">.md</span>
          </div>

          <div className="flex items-center gap-1 sm:gap-2 shrink-0">
            <div className="hidden lg:flex items-center text-xs text-[var(--text-muted)] gap-3 mr-1 font-mono">
              <span>{wordCount} w</span>
              <span>{markdown.length} ch</span>
              <span>~{readTimeMin}m</span>
            </div>

            <button
              type="button"
              onClick={() => void handleSaveActiveDoc()}
              className={`flex items-center gap-1.5 px-2 sm:px-2.5 py-1.5 rounded text-xs font-medium border transition-colors ${
                dirtyDocIds.has(activeDocId)
                  ? 'bg-[var(--selection)] border-[var(--accent)] text-[var(--accent)]'
                  : 'bg-[var(--bg-body)] border-[var(--border-color)] text-[var(--text-primary)] hover:bg-[var(--bg-hover)]'
              }`}
              title="Save Note (Ctrl+S)"
            >
              <Save size={14} />
              <span className="hidden sm:inline">Save</span>
              {dirtyDocIds.has(activeDocId) && (
                <span className="w-1.5 h-1.5 rounded-full bg-[var(--accent)]" aria-label="Unsaved changes" />
              )}
            </button>

            <button
              type="button"
              onClick={handleToggleAutoSave}
              className={`hidden md:flex items-center gap-1 px-2 py-1.5 rounded text-[11px] font-mono border transition-colors ${
                autoSave
                  ? 'bg-emerald-500/10 border-emerald-500/40 text-emerald-500'
                  : 'bg-[var(--bg-body)] border-[var(--border-color)] text-[var(--text-muted)] hover:text-[var(--text-primary)]'
              }`}
              title={autoSave ? 'Auto-Save is ON (Click to switch to Manual Save)' : 'Auto-Save is OFF (Click to enable Auto-Save)'}
            >
              <span>{autoSave ? 'Auto-Save: On' : 'Auto-Save: Off'}</span>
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
                className={`flex items-center gap-1.5 px-2 sm:px-2.5 py-1.5 rounded text-xs font-medium border transition-colors ${
                  syncState.status === 'synced'
                    ? 'bg-emerald-500/10 border-emerald-500/40 text-emerald-500'
                    : syncState.status === 'error'
                    ? 'bg-red-500/10 border-red-500/40 text-red-500'
                    : syncState.connected
                    ? 'bg-[var(--bg-body)] border-[var(--accent)] text-[var(--accent)] hover:bg-[var(--bg-hover)]'
                    : 'bg-[var(--bg-body)] border-[var(--border-color)] text-[var(--text-primary)] hover:bg-[var(--bg-hover)]'
                }`}
                title={syncState.message || 'Two-Way Sync with Google Drive'}
              >
                <Cloud size={14} />
                <span className="hidden sm:inline">
                  {syncState.status === 'syncing' ? 'Syncing...' : syncState.status === 'synced' ? 'Synced' : 'Drive'}
                </span>
              </button>
              {syncState.connected && (
                <button
                  type="button"
                  onClick={() => {
                    clearDriveToken();
                    setSyncState({ status: 'idle', connected: false, message: 'Disconnected Google Drive' });
                  }}
                  className="ml-1 p-1.5 rounded text-[var(--text-muted)] hover:text-red-400 hover:bg-[var(--bg-hover)]"
                  title="Disconnect Google Drive"
                >
                  <LogOut size={13} />
                </button>
              )}
            </div>

            <div className="relative">
              <button
                type="button"
                onClick={() => setExportMenuOpen((v) => !v)}
                className="flex items-center gap-1 sm:gap-1.5 bg-[var(--accent)] hover:bg-[var(--accent-hover)] text-white px-2.5 sm:px-3.5 py-1.5 rounded-[4px] text-xs font-semibold tracking-wide transition-all shadow-sm"
              >
                <Download size={14} strokeWidth={2.5} />
                <span className="hidden sm:inline">EXPORT</span>
                <ChevronDown size={12} />
              </button>

              {exportMenuOpen && (
                <div
                  onMouseLeave={() => setExportMenuOpen(false)}
                  className="absolute right-0 mt-1.5 w-48 rounded-md border border-[var(--border-color)] bg-[var(--bg-panel)] shadow-xl py-1 z-30"
                >
                  <button type="button" onClick={() => { downloadFile(markdown, filename || 'inkmd'); setExportMenuOpen(false); }} className="w-full px-3 py-2 text-left text-xs hover:bg-[var(--bg-hover)] hover:text-[var(--accent)] flex items-center gap-2">
                    <FileText size={13} /> Download Markdown (.md)
                  </button>
                  <button type="button" onClick={() => { exportHtmlFile(filename, previewRef.current); setExportMenuOpen(false); }} className="w-full px-3 py-2 text-left text-xs hover:bg-[var(--bg-hover)] hover:text-[var(--accent)] flex items-center gap-2">
                    <FileCode size={13} /> Export HTML (.html)
                  </button>
                  <button type="button" onClick={() => { copyHtmlToClipboard(previewRef.current); setExportMenuOpen(false); }} className="w-full px-3 py-2 text-left text-xs hover:bg-[var(--bg-hover)] hover:text-[var(--accent)] flex items-center gap-2">
                    <Copy size={13} /> Copy Rendered HTML
                  </button>
                  <button type="button" onClick={() => { setExportMenuOpen(false); window.print(); }} className="w-full px-3 py-2 text-left text-xs hover:bg-[var(--bg-hover)] hover:text-[var(--accent)] flex items-center gap-2">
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
          onCreateTab={handleCreateDoc}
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
            setTimeout(() => setCopied(false), 2000);
          }}
          onClear={() => {
            if (window.confirm('Clear all content in this note?')) {
              updateActiveDoc({ content: '' });
              editorRef.current?.focus();
            }
          }}
          onEnterZen={() => setZenMode(true)}
        />
      )}

      <div className="flex-1 flex overflow-hidden relative">
        {zenMode && (
          <button
            type="button"
            onClick={() => setZenMode(false)}
            className="no-print absolute top-3 right-3 z-30 p-2 rounded bg-[var(--bg-panel)] border border-[var(--border-color)] text-[var(--text-secondary)] hover:text-[var(--heading-color)]"
            title="Exit Zen Mode"
          >
            <Minimize2 size={16} />
          </button>
        )}

        {showFiles && !zenMode && (
          <FilesSidebar
            documents={documents}
            activeDocId={activeDoc?.id ?? ''}
            onSelect={handleSelectDoc}
            onCreate={handleCreateDoc}
            onRename={handleRenameDoc}
            onDelete={handleDeleteDoc}
            onOpenDiskFile={handleOpenDiskFile}
            onClose={() => setShowFiles(false)}
          />
        )}

        {showOutline && !zenMode && (
          <OutlineSidebar
            markdown={markdown}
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
              value={markdown}
              theme={theme}
              fontSize={fontSize}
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
              onScroll={handlePreviewScroll}
              onUpdateMarkdown={handlePreviewUpdateMarkdown}
            />
          </section>
        )}
      </div>

      {!zenMode && (
        <footer className="no-print flex-none h-8 bg-[var(--bg-panel)] border-t border-[var(--border-color)] flex items-center justify-between px-4 text-[11px] text-[var(--text-muted)] font-mono">
          <div className="flex items-center gap-4">
            <span>Ln {cursor.line}, Col {cursor.col}</span>
            <span className="hidden sm:inline">UTF-8</span>
            {dirtyDocIds.has(activeDocId) && !autoSave && (
              <span className="text-[var(--accent)]">Unsaved</span>
            )}
            {saveMessage && (
              <span className="text-emerald-500">{saveMessage}</span>
            )}
            {syncState.message && (
              <span className={syncState.status === 'error' ? 'text-red-400' : syncState.status === 'synced' ? 'text-emerald-400' : 'text-[var(--accent)]'}>
                {syncState.message}
              </span>
            )}
          </div>
          <div className="flex items-center gap-1 opacity-75 hover:opacity-100 transition-opacity">
            <a href="https://github.com/Crystal-Studio-Labs" target="_blank" rel="noopener noreferrer" className="hover:text-[var(--heading-color)] transition-colors">
              Crystal Studio Labs
            </a>
            <ChevronRight size={10} />
            <a href="https://sahooshuvranshu.is-a.dev" target="_blank" rel="noopener noreferrer" className="text-[var(--accent)] hover:underline">
              Shuvranshu
            </a>
          </div>
        </footer>
      )}

      <CommandPalette isOpen={paletteOpen} onClose={() => setPaletteOpen(false)} actions={commandActions} />
      <SettingsModal
        isOpen={settingsOpen}
        theme={theme}
        fontSize={fontSize}
        showLineNumbers={showLineNumbers}
        syncScroll={syncScroll}
        autoSave={autoSave}
        docCount={documents.length}
        driveConnected={syncState.connected}
        onClose={() => setSettingsOpen(false)}
        onChangeTheme={setTheme}
        onChangeFontSize={handleChangeFontSize}
        onToggleLineNumbers={handleToggleLineNumbers}
        onToggleSyncScroll={() => setSyncScroll((v) => !v)}
        onToggleAutoSave={handleToggleAutoSave}
        onRestoreWelcomeNote={handleRestoreWelcomeNote}
        onOpenDriveSync={() => setDriveModalOpen(true)}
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
        message={syncState.message}
        hasClientId={Boolean(import.meta.env.VITE_GOOGLE_CLIENT_ID)}
        onClose={() => setDriveModalOpen(false)}
        onSync={handleDriveSync}
        onDisconnect={() => {
          clearDriveToken();
          setSyncState({ status: 'idle', connected: false, message: 'Disconnected Google Drive' });
        }}
      />
    </div>
  );
};

export default App;
