import React, { useState, useRef, useEffect, useMemo, useCallback } from 'react';
import ReactMarkdown from 'react-markdown';
import remarkGfm from 'remark-gfm';
import remarkMath from 'remark-math';
import remarkFrontmatter from 'remark-frontmatter';
import remarkGemoji from 'remark-gemoji';
import rehypeHighlight from 'rehype-highlight';
import rehypeKatex from 'rehype-katex';
import rehypeSlug from 'rehype-slug';
import rehypeAutolinkHeadings from 'rehype-autolink-headings';
import {
  Bold, Italic, Strikethrough, Code,
  Heading1, Heading2, Heading3,
  List, ListOrdered, CheckSquare,
  Link as LinkIcon, Image as ImageIcon,
  Quote, Minus, Table as TableIcon,
  Download, Trash2, Copy, Check, Terminal,
  Undo, Redo, Calendar, Clock, Monitor, Edit3,
  FileText, ChevronRight, ChevronDown, ListTree,
  FolderOpen, Maximize2, Minimize2, Cloud, Command,
  Link2, Printer, FileCode, LogOut, Tag
} from 'lucide-react';
import { IconBtn } from './components/IconBtn';
import {
  CodeMirrorEditor,
  type CodeMirrorEditorHandle,
  type CursorPosition
} from './components/CodeMirrorEditor';
import { MermaidBlock } from './components/MermaidBlock';
import { CodeBlock } from './components/CodeBlock';
import { CalloutBlock } from './components/CalloutBlock';
import { OutlineSidebar } from './components/OutlineSidebar';
import { FilesSidebar } from './components/FilesSidebar';
import { CommandPalette, type CommandAction } from './components/CommandPalette';
import {
  downloadFile,
  getWordCount,
  getCurrentDate,
  getCurrentTime,
  TABLE_TEMPLATE
} from './lib/markdownUtils';
import {
  parseFrontmatter,
  toggleNthTask,
  detectCalloutType,
  type HeadingItem
} from './lib/markdownExtensions';
import {
  type InkDocument,
  initializeVault,
  saveDocument,
  deleteDocument,
  createNewDocument,
  setActiveDocumentId
} from './lib/localStore';
import { exportHtmlFile, copyHtmlToClipboard } from './lib/exportUtils';
import {
  getStoredDriveToken,
  clearDriveToken,
  requestDriveAuth,
  runTwoWaySync
} from './lib/googleDriveSync';

function extractTextFromChildren(node: React.ReactNode): string {
  if (typeof node === 'string' || typeof node === 'number') return String(node);
  if (Array.isArray(node)) return node.map(extractTextFromChildren).join('');
  if (React.isValidElement<{ children?: React.ReactNode }>(node)) {
    return extractTextFromChildren(node.props.children);
  }
  return '';
}

const App: React.FC = () => {
  const [documents, setDocuments] = useState<InkDocument[]>([]);
  const [activeDocId, setActiveDocId] = useState<string>('');
  const [copied, setCopied] = useState(false);
  const [showMobilePreview, setShowMobilePreview] = useState(false);
  const [showFiles, setShowFiles] = useState(false);
  const [showOutline, setShowOutline] = useState(false);
  const [syncScroll, setSyncScroll] = useState(true);
  const [zenMode, setZenMode] = useState(false);
  const [paletteOpen, setPaletteOpen] = useState(false);
  const [exportMenuOpen, setExportMenuOpen] = useState(false);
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
  const diskFileHandleRef = useRef<any>(null);

  // Initialize IndexedDB Vault
  useEffect(() => {
    initializeVault().then(({ docs, activeId }) => {
      setDocuments(docs);
      setActiveDocId(activeId);
    });
  }, []);

  const activeDoc = useMemo(
    () => documents.find((d) => d.id === activeDocId) ?? documents[0],
    [documents, activeDocId]
  );

  const markdown = activeDoc?.content ?? '';
  const filename = activeDoc?.title ?? 'untitled';

  const updateActiveDoc = useCallback(
    (patch: Partial<InkDocument>) => {
      setDocuments((prev) =>
        prev.map((doc) => {
          if (doc.id !== activeDocId) return doc;
          const updated: InkDocument = {
            ...doc,
            ...patch,
            updatedAt: new Date().toISOString(),
          };
          saveDocument(updated);
          return updated;
        })
      );
    },
    [activeDocId]
  );

  // Global Shortcuts: Ctrl+K (Palette), Ctrl+S (Save to Disk / Download)
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'k') {
        e.preventDefault();
        setPaletteOpen((prev) => !prev);
      } else if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 's') {
        e.preventDefault();
        if (diskFileHandleRef.current) {
          diskFileHandleRef.current
            .createWritable()
            .then(async (writable: any) => {
              await writable.write(markdown);
              await writable.close();
            })
            .catch(() => downloadFile(markdown, filename || 'inkmd'));
        } else {
          downloadFile(markdown, filename || 'inkmd');
        }
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [markdown, filename]);

  const handleSelectDoc = (id: string) => {
    diskFileHandleRef.current = null;
    setActiveDocId(id);
    setActiveDocumentId(id);
  };

  const handleCreateDoc = async () => {
    const newDoc = createNewDocument(`note-${documents.length + 1}`, '# New Note\n\n');
    await saveDocument(newDoc);
    setDocuments((prev) => [newDoc, ...prev]);
    handleSelectDoc(newDoc.id);
  };

  const handleDeleteDoc = async (id: string) => {
    if (documents.length <= 1) return;
    await deleteDocument(id);
    const remaining = documents.filter((d) => d.id !== id);
    setDocuments(remaining);
    if (activeDocId === id && remaining[0]) {
      handleSelectDoc(remaining[0].id);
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
        diskFileHandleRef.current = handle;
        const doc = createNewDocument(file.name.replace(/\.(md|markdown|txt)$/i, ''), content);
        await saveDocument(doc);
        setDocuments((prev) => [doc, ...prev]);
        handleSelectDoc(doc.id);
        return;
      } catch {
        // User cancelled or API unavailable
      }
    }
    fileInputRef.current?.click();
  };

  const handleFileInputChange = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    const content = await file.text();
    const doc = createNewDocument(file.name.replace(/\.(md|markdown|txt)$/i, ''), content);
    await saveDocument(doc);
    setDocuments((prev) => [doc, ...prev]);
    handleSelectDoc(doc.id);
    e.target.value = '';
  };

  const handleDropFile = async (e: React.DragEvent) => {
    e.preventDefault();
    const file = e.dataTransfer.files?.[0];
    if (!file) return;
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

  const handleDisconnectDrive = () => {
    clearDriveToken();
    setSyncState({ status: 'idle', connected: false, message: 'Disconnected Google Drive' });
  };

  const handleCopyMarkdown = async () => {
    await navigator.clipboard.writeText(markdown);
    setCopied(true);
    setTimeout(() => setCopied(false), 2000);
  };

  const handleClear = () => {
    if (window.confirm('Clear all content in this note? This can be undone with Ctrl+Z.')) {
      updateActiveDoc({ content: '' });
      editorRef.current?.focus();
    }
  };

  const handleSelectHeading = (heading: HeadingItem) => {
    editorRef.current?.scrollToLine(heading.line);
    const target = previewRef.current?.querySelector(`#${CSS.escape(heading.slug)}`);
    target?.scrollIntoView({ behavior: 'smooth', block: 'start' });
  };

  const handleEditorScrollRatio = (ratio: number) => {
    if (!syncScroll || !previewRef.current) return;
    const el = previewRef.current;
    const max = el.scrollHeight - el.clientHeight;
    if (max <= 0) return;
    suppressPreviewScrollRef.current = true;
    el.scrollTop = ratio * max;
    requestAnimationFrame(() => {
      suppressPreviewScrollRef.current = false;
    });
  };

  const handlePreviewScroll = () => {
    if (!syncScroll || suppressPreviewScrollRef.current || !previewRef.current) return;
    const el = previewRef.current;
    const max = el.scrollHeight - el.clientHeight;
    if (max > 0) {
      editorRef.current?.setScrollRatio(el.scrollTop / max);
    }
  };

  const { metadata: frontmatter, body: previewBody, raw: rawFrontmatter } = useMemo(
    () => parseFrontmatter(markdown),
    [markdown]
  );

  const wordCount = getWordCount(markdown);
  const readTimeMin = Math.max(1, Math.ceil(wordCount / 200));

  const commandActions: CommandAction[] = useMemo(
    () => [
      { id: 'new-note', category: 'Vault', label: 'Create New Note', run: handleCreateDoc },
      { id: 'toggle-vault', category: 'View', label: showFiles ? 'Hide Vault Sidebar' : 'Show Vault Sidebar', run: () => setShowFiles((v) => !v) },
      { id: 'toggle-outline', category: 'View', label: showOutline ? 'Hide Outline Sidebar' : 'Show Outline Sidebar', run: () => setShowOutline((v) => !v) },
      { id: 'toggle-zen', category: 'View', label: zenMode ? 'Exit Zen Mode' : 'Enter Zen Mode', run: () => setZenMode((v) => !v) },
      { id: 'toggle-sync-scroll', category: 'View', label: syncScroll ? 'Disable Sync Scroll' : 'Enable Sync Scroll', run: () => setSyncScroll((v) => !v) },
      { id: 'open-disk', category: 'File', label: 'Open Local .md File...', run: handleOpenDiskFile },
      { id: 'export-md', category: 'Export', label: 'Export Markdown (.md)', shortcut: 'Ctrl+S', run: () => downloadFile(markdown, filename || 'inkmd') },
      { id: 'export-html', category: 'Export', label: 'Export Styled HTML (.html)', run: () => exportHtmlFile(filename, previewRef.current) },
      { id: 'copy-html', category: 'Export', label: 'Copy Rendered HTML', run: () => copyHtmlToClipboard(previewRef.current) },
      { id: 'export-pdf', category: 'Export', label: 'Print / Save as PDF', run: () => window.print() },
      { id: 'sync-drive', category: 'Cloud', label: 'Sync with Google Drive', run: handleDriveSync },
      { id: 'insert-table', category: 'Insert', label: 'Insert Markdown Table', run: () => editorRef.current?.insertSyntax(TABLE_TEMPLATE) },
      { id: 'insert-callout', category: 'Insert', label: 'Insert Note Callout', run: () => editorRef.current?.insertSyntax('\n> [!NOTE]\n> ', '', 'Important context here.') },
      { id: 'insert-mermaid', category: 'Insert', label: 'Insert Mermaid Flowchart', run: () => editorRef.current?.insertSyntax('\n```mermaid\nflowchart LR\n  A[Start] --> B[Finish]\n```\n') },
      { id: 'insert-math', category: 'Insert', label: 'Insert KaTeX Math Block', run: () => editorRef.current?.insertSyntax('\n$$\n', '\n$$\n', 'E = mc^2') },
    ],
    [showFiles, showOutline, zenMode, syncScroll, markdown, filename, documents.length]
  );

  // Track checkbox order during each render so clicking any checkbox toggles its exact line
  let taskRenderIndex = 0;

  return (
    <div
      onDragOver={(e) => e.preventDefault()}
      onDrop={handleDropFile}
      className="flex flex-col h-screen overflow-hidden bg-[#121212] text-gray-300 font-sans selection:bg-orange-500/30 selection:text-white"
    >
      <input
        ref={fileInputRef}
        type="file"
        accept=".md,.markdown,.txt"
        className="hidden"
        onChange={handleFileInputChange}
      />

      {/* Top Navigation */}
      {!zenMode && (
        <header className="no-print flex-none h-14 bg-[#1a1a1a] border-b border-[#333] flex items-center justify-between px-4 z-20">
          <div className="flex items-center gap-2.5">
            <IconBtn
              onClick={() => setShowFiles((v) => !v)}
              icon={<FolderOpen size={17} />}
              label="Toggle Vault Sidebar"
              active={showFiles}
            />
            <IconBtn
              onClick={() => setShowOutline((v) => !v)}
              icon={<ListTree size={17} />}
              label="Toggle Outline Sidebar"
              active={showOutline}
            />
            <div className="bg-orange-600/10 border border-orange-500/20 p-1.5 rounded text-orange-500 ml-1">
              <Terminal size={18} strokeWidth={2.5} />
            </div>
            <div className="flex flex-col justify-center">
              <h1 className="font-bold text-gray-100 text-sm tracking-wide leading-none">
                INK<span className="text-orange-500">MD</span>
              </h1>
              <span className="text-[10px] text-gray-500 font-mono mt-0.5">v2.0.0</span>
            </div>
          </div>

          {/* File Name Input */}
          <div className="flex items-center gap-2 bg-[#121212] border border-[#333] rounded px-3 py-1.5 focus-within:border-orange-500/50 transition-colors mx-2 max-w-xs flex-1 sm:flex-none">
            <FileText size={14} className="text-gray-500 shrink-0" />
            <input
              type="text"
              value={filename}
              onChange={(e) => updateActiveDoc({ title: e.target.value })}
              className="bg-transparent border-none outline-none text-xs text-gray-300 placeholder-gray-600 w-full sm:w-32 font-mono"
              placeholder="filename"
              spellCheck={false}
            />
            <span className="text-xs text-gray-600 font-mono select-none">.md</span>
          </div>

          <div className="flex items-center gap-2">
            <div className="hidden lg:flex items-center text-xs text-gray-500 gap-3 mr-1 font-mono">
              <span>{wordCount} w</span>
              <span>{markdown.length} ch</span>
              <span>~{readTimeMin}m</span>
            </div>

            <button
              type="button"
              onClick={() => setPaletteOpen(true)}
              className="hidden md:flex items-center gap-1.5 bg-[#121212] border border-[#333] hover:border-orange-500/40 px-2.5 py-1.5 rounded text-xs text-gray-400 hover:text-white transition-colors"
              title="Command Palette (Ctrl+K)"
            >
              <Command size={13} className="text-orange-500" />
              <span className="font-mono text-[11px]">Ctrl+K</span>
            </button>

            <div className="flex items-center">
              <button
                type="button"
                onClick={handleDriveSync}
                className={`flex items-center gap-1.5 px-2.5 py-1.5 rounded text-xs font-medium border transition-colors ${
                  syncState.status === 'synced'
                    ? 'bg-emerald-500/10 border-emerald-500/40 text-emerald-400'
                    : syncState.status === 'error'
                    ? 'bg-red-500/10 border-red-500/40 text-red-400'
                    : syncState.connected
                    ? 'bg-[#121212] border-orange-500/40 text-orange-400 hover:bg-[#262626]'
                    : 'bg-[#121212] border-[#333] text-gray-300 hover:bg-[#262626]'
                }`}
                title={syncState.message || 'Two-Way Sync with Google Drive'}
              >
                <Cloud size={14} />
                <span className="hidden sm:inline">
                  {syncState.status === 'syncing'
                    ? 'Syncing...'
                    : syncState.status === 'synced'
                    ? 'Synced'
                    : 'Drive'}
                </span>
              </button>
              {syncState.connected && (
                <button
                  type="button"
                  onClick={handleDisconnectDrive}
                  className="ml-1 p-1.5 rounded text-gray-500 hover:text-red-400 hover:bg-[#262626]"
                  title="Disconnect Google Drive"
                >
                  <LogOut size={13} />
                </button>
              )}
            </div>

            {/* Export Dropdown */}
            <div className="relative">
              <button
                type="button"
                onClick={() => setExportMenuOpen((v) => !v)}
                className="flex items-center gap-1.5 bg-orange-600 hover:bg-orange-500 text-white px-3.5 py-1.5 rounded-[4px] text-xs font-semibold tracking-wide transition-all shadow-sm"
              >
                <Download size={14} strokeWidth={2.5} />
                <span className="hidden sm:inline">EXPORT</span>
                <ChevronDown size={12} />
              </button>

              {exportMenuOpen && (
                <div
                  onMouseLeave={() => setExportMenuOpen(false)}
                  className="absolute right-0 mt-1.5 w-48 rounded-md border border-[#333] bg-[#1a1a1a] shadow-xl py-1 z-30"
                >
                  <button
                    type="button"
                    onClick={() => {
                      downloadFile(markdown, filename || 'inkmd');
                      setExportMenuOpen(false);
                    }}
                    className="w-full px-3 py-2 text-left text-xs text-gray-200 hover:bg-[#262626] hover:text-orange-400 flex items-center gap-2"
                  >
                    <FileText size={13} /> Download Markdown (.md)
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      exportHtmlFile(filename, previewRef.current);
                      setExportMenuOpen(false);
                    }}
                    className="w-full px-3 py-2 text-left text-xs text-gray-200 hover:bg-[#262626] hover:text-orange-400 flex items-center gap-2"
                  >
                    <FileCode size={13} /> Export HTML (.html)
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      copyHtmlToClipboard(previewRef.current);
                      setExportMenuOpen(false);
                    }}
                    className="w-full px-3 py-2 text-left text-xs text-gray-200 hover:bg-[#262626] hover:text-orange-400 flex items-center gap-2"
                  >
                    <Copy size={13} /> Copy Rendered HTML
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      setExportMenuOpen(false);
                      window.print();
                    }}
                    className="w-full px-3 py-2 text-left text-xs text-gray-200 hover:bg-[#262626] hover:text-orange-400 flex items-center gap-2"
                  >
                    <Printer size={13} /> Print / Save as PDF
                  </button>
                </div>
              )}
            </div>
          </div>
        </header>
      )}

      {/* Main Toolbar */}
      {!zenMode && (
        <div className="no-print flex-none bg-[#1a1a1a] border-b border-[#333] py-1.5 px-4 flex items-center gap-3 overflow-x-auto scrollbar-hide">
          <div className="flex items-center bg-[#121212] rounded border border-[#333] p-0.5 shrink-0">
            <IconBtn onClick={() => editorRef.current?.undo()} icon={<Undo size={16} />} label="Undo (Ctrl+Z)" />
            <IconBtn onClick={() => editorRef.current?.redo()} icon={<Redo size={16} />} label="Redo (Ctrl+Y)" />
          </div>

          <div className="flex items-center gap-0.5 shrink-0">
            <IconBtn onClick={() => editorRef.current?.insertSyntax('**', '**', 'bold')} icon={<Bold size={17} />} label="Bold (Ctrl+B)" />
            <IconBtn onClick={() => editorRef.current?.insertSyntax('*', '*', 'italic')} icon={<Italic size={17} />} label="Italic (Ctrl+I)" />
            <IconBtn onClick={() => editorRef.current?.insertSyntax('~~', '~~', 'strike')} icon={<Strikethrough size={17} />} label="Strikethrough" />
          </div>

          <div className="w-px h-5 bg-[#333] shrink-0" />

          <div className="flex items-center gap-0.5 shrink-0">
            <IconBtn onClick={() => editorRef.current?.insertSyntax('# ', '', 'Heading 1')} icon={<Heading1 size={17} />} label="Heading 1" />
            <IconBtn onClick={() => editorRef.current?.insertSyntax('## ', '', 'Heading 2')} icon={<Heading2 size={17} />} label="Heading 2" />
            <IconBtn onClick={() => editorRef.current?.insertSyntax('### ', '', 'Heading 3')} icon={<Heading3 size={17} />} label="Heading 3" />
          </div>

          <div className="w-px h-5 bg-[#333] shrink-0" />

          <div className="flex items-center gap-0.5 shrink-0">
            <IconBtn onClick={() => editorRef.current?.insertSyntax('- ', '', 'List item')} icon={<List size={17} />} label="Bullet List" />
            <IconBtn onClick={() => editorRef.current?.insertSyntax('1. ', '', 'List item')} icon={<ListOrdered size={17} />} label="Numbered List" />
            <IconBtn onClick={() => editorRef.current?.insertSyntax('- [ ] ', '', 'Task')} icon={<CheckSquare size={17} />} label="Task List" />
            <IconBtn onClick={() => editorRef.current?.insertSyntax('> ', '', 'Quote')} icon={<Quote size={17} />} label="Blockquote" />
          </div>

          <div className="w-px h-5 bg-[#333] shrink-0" />

          <div className="flex items-center gap-0.5 shrink-0">
            <IconBtn onClick={() => editorRef.current?.insertSyntax('```ts\n', '\n```', '// code')} icon={<Terminal size={17} />} label="Code Block" />
            <IconBtn onClick={() => editorRef.current?.insertSyntax('`', '`', 'code')} icon={<Code size={17} />} label="Inline Code" />
            <IconBtn onClick={() => editorRef.current?.insertSyntax('[', '](https://)', 'link')} icon={<LinkIcon size={17} />} label="Link" />
            <IconBtn onClick={() => editorRef.current?.insertSyntax('![', '](https://)', 'alt')} icon={<ImageIcon size={17} />} label="Image" />
            <IconBtn onClick={() => editorRef.current?.insertSyntax(TABLE_TEMPLATE, '', '')} icon={<TableIcon size={17} />} label="Insert Table" />
            <IconBtn onClick={() => editorRef.current?.insertSyntax('\n---\n', '')} icon={<Minus size={17} />} label="Horizontal Rule" />
          </div>

          <div className="w-px h-5 bg-[#333] shrink-0" />

          <div className="flex items-center gap-0.5 shrink-0">
            <IconBtn onClick={() => editorRef.current?.insertSyntax(getCurrentDate())} icon={<Calendar size={17} />} label="Insert Date" />
            <IconBtn onClick={() => editorRef.current?.insertSyntax(getCurrentTime())} icon={<Clock size={17} />} label="Insert Time" />
          </div>

          <div className="flex-1" />

          <div className="flex items-center gap-1.5 shrink-0 pl-3 border-l border-[#333]">
            <IconBtn
              onClick={() => setSyncScroll((v) => !v)}
              icon={<Link2 size={16} />}
              label={syncScroll ? 'Sync Scroll: ON' : 'Sync Scroll: OFF'}
              active={syncScroll}
            />
            <IconBtn
              onClick={handleCopyMarkdown}
              icon={copied ? <Check size={16} className="text-green-500" /> : <Copy size={16} />}
              label="Copy Markdown"
            />
            <IconBtn
              onClick={handleClear}
              icon={<Trash2 size={16} className="text-red-400" />}
              label="Clear Editor"
            />
            <IconBtn
              onClick={() => setZenMode(true)}
              icon={<Maximize2 size={16} />}
              label="Zen Mode"
            />
            <button
              type="button"
              className="md:hidden ml-1 p-1.5 text-gray-400 hover:text-white bg-[#262626] rounded"
              onClick={() => setShowMobilePreview(!showMobilePreview)}
              title="Toggle Mobile Preview"
            >
              {showMobilePreview ? <Edit3 size={17} /> : <Monitor size={17} />}
            </button>
          </div>
        </div>
      )}

      {/* Workspace Split */}
      <div className="flex-1 flex overflow-hidden relative">
        {zenMode && (
          <button
            type="button"
            onClick={() => setZenMode(false)}
            className="no-print absolute top-3 right-3 z-30 p-2 rounded bg-[#1a1a1a]/90 border border-[#333] text-gray-400 hover:text-white"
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

        {/* Editor Pane */}
        <section
          className={`no-print flex-1 flex flex-col bg-[#121212] relative min-w-0 ${
            showMobilePreview ? 'hidden md:flex' : 'flex'
          }`}
        >
          <div className="absolute top-0 right-4 bg-[#1a1a1a] border border-t-0 border-[#333] px-2 py-0.5 rounded-b text-[10px] font-mono text-gray-500 uppercase tracking-widest z-10 pointer-events-none">
            Markdown Input
          </div>
          <CodeMirrorEditor
            ref={editorRef}
            value={markdown}
            onChange={(val) => updateActiveDoc({ content: val })}
            onCursorChange={setCursor}
            onScrollRatioChange={handleEditorScrollRatio}
          />
        </section>

        {/* Divider */}
        <div className="no-print hidden md:block w-px bg-[#333] flex-none z-10" />

        {/* Preview Pane */}
        <section
          className={`print-only-preview flex-1 flex flex-col bg-[#1a1a1a] relative min-w-0 ${
            showMobilePreview ? 'flex' : 'hidden md:flex'
          }`}
        >
          <div className="no-print absolute top-0 right-4 bg-[#262626] border border-t-0 border-[#333] px-2 py-0.5 rounded-b text-[10px] font-mono text-gray-400 uppercase tracking-widest z-10 pointer-events-none">
            Preview Output
          </div>
          <div
            ref={previewRef}
            onScroll={handlePreviewScroll}
            className="flex-1 overflow-y-auto p-6 md:p-10 markdown-preview"
          >
            {frontmatter && (
              <div className="mb-6 rounded-md border border-[#333333] bg-[#121212] p-3 text-xs font-mono">
                <div className="flex items-center gap-1.5 text-orange-500 uppercase tracking-wider text-[10px] mb-2">
                  <Tag size={12} /> Frontmatter
                </div>
                <div className="flex flex-wrap gap-2">
                  {Object.entries(frontmatter).map(([k, v]) => (
                    <span
                      key={k}
                      className="px-2 py-0.5 rounded bg-[#1a1a1a] border border-[#333] text-gray-300"
                    >
                      <span className="text-gray-500">{k}:</span>{' '}
                      {Array.isArray(v) ? v.join(', ') : String(v)}
                    </span>
                  ))}
                </div>
              </div>
            )}

            <ReactMarkdown
              remarkPlugins={[remarkGfm, remarkMath, remarkFrontmatter, remarkGemoji]}
              rehypePlugins={[
                rehypeSlug,
                [rehypeAutolinkHeadings, { behavior: 'wrap' }],
                rehypeHighlight,
                rehypeKatex,
              ]}
              components={{
                pre({ children }) {
                  const child = React.Children.toArray(children)[0];
                  if (React.isValidElement<{ className?: string; children?: React.ReactNode }>(child)) {
                    const className = child.props.className || '';
                    const match = /language-([\w-]+)/.exec(className);
                    const lang = match?.[1];
                    const rawCode = extractTextFromChildren(child.props.children).replace(/\n$/, '');
                    if (lang === 'mermaid') {
                      return <MermaidBlock chart={rawCode} />;
                    }
                    return (
                      <CodeBlock language={lang} rawCode={rawCode}>
                        {children}
                      </CodeBlock>
                    );
                  }
                  return <pre>{children}</pre>;
                },
                blockquote({ children }) {
                  const rawText = extractTextFromChildren(children);
                  const firstLine = rawText.split('\n')[0] || '';
                  const callout = detectCalloutType(firstLine);
                  if (callout) {
                    const childArray = React.Children.toArray(children);
                    const updatedChildren = childArray.map((node, index) => {
                      if (index === 0 && React.isValidElement<{ children?: React.ReactNode }>(node)) {
                        const innerText = extractTextFromChildren(node.props.children);
                        const remainder = innerText.replace(/^\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\][^\n]*\n?/i, '');
                        return remainder ? <p key={index}>{remainder}</p> : null;
                      }
                      return node;
                    });
                    return (
                      <CalloutBlock kind={callout.kind} title={callout.title}>
                        {updatedChildren}
                      </CalloutBlock>
                    );
                  }
                  return <blockquote>{children}</blockquote>;
                },
                input({ type, checked, ...props }) {
                  if (type === 'checkbox') {
                    const currentIndex = taskRenderIndex++;
                    return (
                      <input
                        {...props}
                        type="checkbox"
                        checked={Boolean(checked)}
                        disabled={false}
                        onChange={() => {
                          const updatedBody = toggleNthTask(previewBody, currentIndex);
                          updateActiveDoc({ content: `${rawFrontmatter ?? ''}${updatedBody}` });
                        }}
                      />
                    );
                  }
                  return <input type={type} checked={checked} {...props} />;
                },
              }}
            >
              {previewBody}
            </ReactMarkdown>
            <div className="h-12" />
          </div>
        </section>
      </div>

      {/* Footer */}
      {!zenMode && (
        <footer className="no-print flex-none h-8 bg-[#1a1a1a] border-t border-[#333] flex items-center justify-between px-4 text-[11px] text-gray-500 font-mono">
          <div className="flex items-center gap-4">
            <span>
              Ln {cursor.line}, Col {cursor.col}
            </span>
            <span className="hidden sm:inline">UTF-8</span>
            {syncState.message && (
              <span
                className={
                  syncState.status === 'error'
                    ? 'text-red-400'
                    : syncState.status === 'synced'
                    ? 'text-emerald-400'
                    : 'text-orange-400'
                }
              >
                {syncState.message}
              </span>
            )}
          </div>
          <div className="flex items-center gap-1 opacity-75 hover:opacity-100 transition-opacity">
            <a
              href="https://github.com/crystal-studio-development"
              target="_blank"
              rel="noopener noreferrer"
              className="hover:text-gray-300 transition-colors"
            >
              Crystal Studio Dev
            </a>
            <ChevronRight size={10} />
            <a
              href="https://sahooshuvranshu.is-a.dev"
              target="_blank"
              rel="noopener noreferrer"
              className="text-orange-500 hover:text-orange-400 transition-colors"
            >
              Shuvranshu
            </a>
          </div>
        </footer>
      )}

      <CommandPalette
        isOpen={paletteOpen}
        onClose={() => setPaletteOpen(false)}
        actions={commandActions}
      />
    </div>
  );
};

export default App;
