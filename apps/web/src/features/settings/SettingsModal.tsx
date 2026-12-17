import React, { useEffect, useState } from 'react';
import {
  Settings,
  X,
  Palette,
  Type,
  FolderKanban,
  History,
  Check,
  FilePlus2,
  Cloud,
  Database,
  Keyboard,
} from 'lucide-react';
import { INK_THEMES, type InkTheme } from '../../core/theme';
import {
  CHANGELOG_ENTRIES,
  INKMD_VERSION,
  type ChangelogCategory,
} from '../../core/changelog';

export type SettingsTab = 'appearance' | 'editor' | 'workspace' | 'changelog';

interface SettingsModalProps {
  isOpen: boolean;
  theme: InkTheme;
  fontSize: number;
  showLineNumbers: boolean;
  syncScroll: boolean;
  autoSave?: boolean;
  docCount: number;
  driveConnected?: boolean;
  initialTab?: SettingsTab;
  onClose: () => void;
  onChangeTheme: (theme: InkTheme) => void;
  onChangeFontSize: (size: number) => void;
  onToggleLineNumbers: () => void;
  onToggleSyncScroll: () => void;
  onToggleAutoSave?: () => void;
  onRestoreWelcomeNote: () => void;
  onOpenDriveSync?: () => void;
}

const TABS: Array<{ id: SettingsTab; label: string; icon: React.ReactNode }> = [
  { id: 'appearance', label: 'Appearance', icon: <Palette size={15} /> },
  { id: 'editor', label: 'Editor', icon: <Type size={15} /> },
  { id: 'workspace', label: 'Workspace', icon: <FolderKanban size={15} /> },
  { id: 'changelog', label: 'Changelog', icon: <History size={15} /> },
];

const CATEGORY_BADGE_STYLES: Record<ChangelogCategory, string> = {
  Added: 'border-emerald-500/35 bg-emerald-500/10 text-emerald-500',
  Changed: 'border-sky-500/35 bg-sky-500/10 text-sky-400',
  Fixed: 'border-amber-500/35 bg-amber-500/10 text-amber-500',
  Security: 'border-purple-500/35 bg-purple-500/10 text-purple-400',
};

export const SettingsModal: React.FC<SettingsModalProps> = ({
  isOpen,
  theme,
  fontSize,
  showLineNumbers,
  syncScroll,
  autoSave = true,
  docCount,
  driveConnected = false,
  initialTab = 'appearance',
  onClose,
  onChangeTheme,
  onChangeFontSize,
  onToggleLineNumbers,
  onToggleSyncScroll,
  onToggleAutoSave,
  onRestoreWelcomeNote,
  onOpenDriveSync,
}) => {
  const [activeTab, setActiveTab] = useState<SettingsTab>(initialTab);

  useEffect(() => {
    if (isOpen) {
      setActiveTab(initialTab);
    }
  }, [isOpen, initialTab]);

  useEffect(() => {
    if (!isOpen) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        onClose();
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [isOpen, onClose]);

  if (!isOpen) return null;

  const activeThemeMeta = INK_THEMES.find((t) => t.id === theme) ?? INK_THEMES[0];

  return (
    <div
      className="no-print fixed inset-0 z-50 flex items-center justify-center bg-black/65 backdrop-blur-xs p-3 sm:p-4"
      onClick={onClose}
    >
      <div
        role="dialog"
        aria-modal="true"
        aria-label="Settings"
        className="w-full max-w-3xl h-[86vh] max-h-[650px] flex flex-col rounded-xl border border-[var(--border-color)] bg-[var(--bg-panel)] shadow-2xl overflow-hidden"
        onClick={(e) => e.stopPropagation()}
      >
        {/* Modal Header */}
        <div className="flex items-center justify-between px-4 sm:px-5 py-3 border-b border-[var(--border-color)] bg-[var(--bg-body)] shrink-0">
          <div className="flex items-center gap-2 text-sm font-semibold text-[var(--heading-color)]">
            <Settings size={16} className="text-[var(--accent)]" />
            <span>Settings</span>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="p-1.5 rounded-md hover:bg-[var(--bg-hover)] text-[var(--text-secondary)] hover:text-[var(--heading-color)] transition-colors"
            title="Close Settings"
            aria-label="Close Settings"
          >
            <X size={15} />
          </button>
        </div>

        {/* Mobile Top Tabs */}
        <nav
          role="tablist"
          aria-label="Settings sections"
          className="flex md:hidden items-center gap-1 px-3 py-2 border-b border-[var(--border-color)] bg-[var(--bg-body)] overflow-x-auto scrollbar-hide shrink-0"
        >
          {TABS.map((tab) => {
            const active = activeTab === tab.id;
            return (
              <button
                key={tab.id}
                type="button"
                role="tab"
                aria-selected={active}
                onClick={() => setActiveTab(tab.id)}
                className={`flex items-center gap-1.5 px-3 py-1.5 rounded-md text-xs font-medium whitespace-nowrap transition-colors border ${
                  active
                    ? 'border-[var(--accent)] bg-[var(--selection)] text-[var(--heading-color)]'
                    : 'border-transparent text-[var(--text-secondary)] hover:bg-[var(--bg-hover)] hover:text-[var(--heading-color)]'
                }`}
              >
                <span className={active ? 'text-[var(--accent)]' : ''}>{tab.icon}</span>
                <span>{tab.label}</span>
              </button>
            );
          })}
        </nav>

        {/* Body: Desktop Left Sidebar Rail + Content Pane */}
        <div className="flex-1 min-h-0 flex overflow-hidden">
          <aside
            role="tablist"
            aria-label="Settings navigation"
            className="hidden md:flex md:w-52 md:flex-col justify-between border-r border-[var(--border-color)] bg-[var(--bg-body)] p-3 shrink-0"
          >
            <div className="space-y-1">
              {TABS.map((tab) => {
                const active = activeTab === tab.id;
                return (
                  <button
                    key={tab.id}
                    type="button"
                    role="tab"
                    aria-selected={active}
                    onClick={() => setActiveTab(tab.id)}
                    className={`w-full flex items-center gap-2.5 px-3 py-2 rounded-md text-xs font-medium text-left transition-colors border ${
                      active
                        ? 'border-[var(--accent)] bg-[var(--selection)] text-[var(--heading-color)] font-semibold'
                        : 'border-transparent text-[var(--text-secondary)] hover:bg-[var(--bg-hover)] hover:text-[var(--heading-color)]'
                    }`}
                  >
                    <span className={active ? 'text-[var(--accent)]' : 'text-[var(--text-muted)]'}>
                      {tab.icon}
                    </span>
                    <span>{tab.label}</span>
                  </button>
                );
              })}
            </div>

            <div className="rounded-md border border-[var(--border-color)] bg-[var(--bg-panel)] px-3 py-2 text-[11px] font-mono text-[var(--text-muted)] space-y-0.5">
              <div className="text-[var(--text-secondary)] font-semibold truncate">
                {activeThemeMeta.label}
              </div>
              <div>
                {fontSize}px · {activeThemeMeta.isDark ? 'Dark' : 'Light'}
              </div>
            </div>
          </aside>

          {/* Active Tab Content */}
          <div className="flex-1 overflow-y-auto p-4 sm:p-6 text-xs text-[var(--text-secondary)]">
            {activeTab === 'appearance' && (
              <section className="space-y-4">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div>
                    <h2 className="text-sm font-semibold text-[var(--heading-color)]">
                      Color Themes
                    </h2>
                    <p className="text-[11px] text-[var(--text-muted)] mt-0.5">
                      Paper Light is the crisp default light workspace, paired with five curated dark palettes.
                    </p>
                  </div>
                  <span className="px-2 py-0.5 rounded border border-[var(--border-color)] bg-[var(--bg-body)] font-mono text-[10px] uppercase tracking-wider text-[var(--text-muted)]">
                    {INK_THEMES.length} Themes
                  </span>
                </div>

                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  {INK_THEMES.map((t) => {
                    const active = t.id === theme;
                    return (
                      <button
                        key={t.id}
                        type="button"
                        onClick={() => onChangeTheme(t.id)}
                        className={`flex items-center justify-between gap-3 p-3 rounded-lg border text-left transition-all ${
                          active
                            ? 'border-[var(--accent)] bg-[var(--selection)] text-[var(--heading-color)]'
                            : 'border-[var(--border-color)] bg-[var(--bg-body)] hover:bg-[var(--bg-hover)]'
                        }`}
                      >
                        <div className="flex items-center gap-3 min-w-0">
                          <span
                            className="w-7 h-7 rounded-full border border-[var(--border-color)] shrink-0 flex items-center justify-center shadow-xs"
                            style={{ backgroundColor: t.swatchBg }}
                          >
                            <span
                              className="w-3 h-3 rounded-full"
                              style={{ backgroundColor: t.swatchAccent }}
                            />
                          </span>
                          <div className="min-w-0">
                            <div className="flex items-center gap-1.5">
                              <span className="font-semibold text-[var(--heading-color)] truncate">
                                {t.label}
                              </span>
                              <span className="text-[9px] font-mono uppercase px-1.5 py-0.5 rounded border border-[var(--border-color)] bg-[var(--bg-panel)] text-[var(--text-muted)] shrink-0">
                                {t.isDark ? 'Dark' : 'Light'}
                              </span>
                            </div>
                            <p className="text-[11px] text-[var(--text-muted)] truncate mt-0.5">
                              {t.description}
                            </p>
                          </div>
                        </div>

                        {active && (
                          <span className="w-5 h-5 rounded-full bg-[var(--accent)] text-white flex items-center justify-center shrink-0">
                            <Check size={12} strokeWidth={2.5} />
                          </span>
                        )}
                      </button>
                    );
                  })}
                </div>
              </section>
            )}

            {activeTab === 'editor' && (
              <section className="space-y-4">
                <div>
                  <h2 className="text-sm font-semibold text-[var(--heading-color)]">
                    Editor Behavior
                  </h2>
                  <p className="text-[11px] text-[var(--text-muted)] mt-0.5">
                    Configure typography, gutter visibility, and split-pane scrolling.
                  </p>
                </div>

                <div className="space-y-3">
                  <div className="rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] p-4 space-y-2.5">
                    <div className="flex items-center justify-between">
                      <div>
                        <div className="font-semibold text-[var(--heading-color)]">
                          Editor Font Size
                        </div>
                        <div className="text-[11px] text-[var(--text-muted)]">
                          Adjust monospace text size in CodeMirror 6 (12px – 20px)
                        </div>
                      </div>
                      <span className="px-2 py-0.5 rounded border border-[var(--border-color)] bg-[var(--bg-panel)] font-mono text-[var(--accent)] font-semibold">
                        {fontSize}px
                      </span>
                    </div>
                    <div className="flex items-center gap-3 pt-1">
                      <span className="text-[10px] font-mono text-[var(--text-muted)]">12</span>
                      <input
                        type="range"
                        aria-label="Editor Font Size"
                        min={12}
                        max={20}
                        value={fontSize}
                        onChange={(e) => onChangeFontSize(Number(e.target.value))}
                        className="flex-1 accent-[var(--accent)]"
                      />
                      <span className="text-[10px] font-mono text-[var(--text-muted)]">20</span>
                    </div>
                  </div>

                  <label className="rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] p-4 flex items-center justify-between gap-4 cursor-pointer hover:bg-[var(--bg-hover)] transition-colors">
                    <div>
                      <div className="font-semibold text-[var(--heading-color)]">
                        Show Line Numbers &amp; Code Folding
                      </div>
                      <div className="text-[11px] text-[var(--text-muted)] mt-0.5">
                        Display line numbers and collapsible section markers in the editor gutter
                      </div>
                    </div>
                    <input
                      type="checkbox"
                      checked={showLineNumbers}
                      onChange={onToggleLineNumbers}
                      className="accent-[var(--accent)] w-4 h-4 shrink-0"
                    />
                  </label>

                  <label className="rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] p-4 flex items-center justify-between gap-4 cursor-pointer hover:bg-[var(--bg-hover)] transition-colors">
                    <div>
                      <div className="font-semibold text-[var(--heading-color)]">
                        Synchronized Split Scrolling
                      </div>
                      <div className="text-[11px] text-[var(--text-muted)] mt-0.5">
                        Keep Markdown input and rendered preview aligned proportionally while scrolling
                      </div>
                    </div>
                    <input
                      type="checkbox"
                      checked={syncScroll}
                      onChange={onToggleSyncScroll}
                      className="accent-[var(--accent)] w-4 h-4 shrink-0"
                    />
                  </label>

                  {onToggleAutoSave && (
                    <label className="rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] p-4 flex items-center justify-between gap-4 cursor-pointer hover:bg-[var(--bg-hover)] transition-colors">
                      <div>
                        <div className="font-semibold text-[var(--heading-color)]">
                          Auto-Save Changes
                        </div>
                        <div className="text-[11px] text-[var(--text-muted)] mt-0.5">
                          Automatically save edits to IndexedDB and opened local .md files as you type
                        </div>
                      </div>
                      <input
                        type="checkbox"
                        checked={autoSave}
                        onChange={onToggleAutoSave}
                        className="accent-[var(--accent)] w-4 h-4 shrink-0"
                      />
                    </label>
                  )}
                </div>

                <div className="rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] p-4 flex items-start gap-3">
                  <Keyboard size={16} className="text-[var(--accent)] shrink-0 mt-0.5" />
                  <div className="space-y-1 text-[11px]">
                    <div className="font-semibold text-[var(--heading-color)]">Quick Shortcuts</div>
                    <p className="text-[var(--text-muted)] leading-relaxed">
                      Type <code className="text-[var(--accent)] font-mono">/</code> in the editor for slash templates,{' '}
                      <code className="font-mono text-[var(--text-primary)]">Ctrl+K</code> for Command Palette,{' '}
                      <code className="font-mono text-[var(--text-primary)]">Ctrl+F</code> for find/replace, and{' '}
                      <code className="font-mono text-[var(--text-primary)]">Ctrl+S</code> to save.
                    </p>
                  </div>
                </div>
              </section>
            )}

            {activeTab === 'workspace' && (
              <section className="space-y-4">
                <div>
                  <h2 className="text-sm font-semibold text-[var(--heading-color)]">
                    Workspace &amp; Storage
                  </h2>
                  <p className="text-[11px] text-[var(--text-muted)] mt-0.5">
                    Manage your offline IndexedDB vault notes, starter template, and optional sync connection.
                  </p>
                </div>

                <div className="rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] p-4 flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                  <div className="flex items-start gap-3">
                    <Database size={16} className="text-[var(--accent)] shrink-0 mt-0.5" />
                    <div>
                      <div className="font-semibold text-[var(--heading-color)]">
                        Local IndexedDB Vault
                      </div>
                      <div className="text-[11px] text-[var(--text-muted)] mt-0.5">
                        {docCount} note{docCount === 1 ? '' : 's'} currently stored offline in your browser
                      </div>
                    </div>
                  </div>
                  <button
                    type="button"
                    onClick={() => {
                      onRestoreWelcomeNote();
                      onClose();
                    }}
                    className="shrink-0 inline-flex items-center justify-center gap-1.5 px-3 py-1.5 rounded-md border border-[var(--border-color)] hover:border-[var(--accent)] hover:text-[var(--accent)] text-xs font-medium text-[var(--heading-color)] transition-colors"
                  >
                    <FilePlus2 size={13} />
                    <span>Load Sample Guide</span>
                  </button>
                </div>

                <div className="rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] p-4 flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                  <div className="flex items-start gap-3">
                    <Cloud size={16} className="text-[var(--accent)] shrink-0 mt-0.5" />
                    <div>
                      <div className="font-semibold text-[var(--heading-color)]">
                        Google Drive Sync
                      </div>
                      <div className="text-[11px] text-[var(--text-muted)] mt-0.5">
                        Status:{' '}
                        <span className="font-mono text-[var(--text-primary)]">
                          {driveConnected ? 'Connected' : 'Not connected (Local-only mode)'}
                        </span>
                      </div>
                    </div>
                  </div>
                  {onOpenDriveSync && (
                    <button
                      type="button"
                      onClick={() => {
                        onClose();
                        onOpenDriveSync();
                      }}
                      className="shrink-0 inline-flex items-center justify-center gap-1.5 px-3 py-1.5 rounded-md border border-[var(--border-color)] hover:border-[var(--accent)] hover:text-[var(--accent)] text-xs font-medium text-[var(--heading-color)] transition-colors"
                    >
                      <Cloud size={13} />
                      <span>Manage Drive Sync</span>
                    </button>
                  )}
                </div>
              </section>
            )}

            {activeTab === 'changelog' && (
              <section className="space-y-4">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div>
                    <h2 className="text-sm font-semibold text-[var(--heading-color)]">
                      Release Changelog
                    </h2>
                    <p className="text-[11px] text-[var(--text-muted)] mt-0.5">
                      Bundled offline release history for InkMD Web.
                    </p>
                  </div>
                  <span className="px-2 py-0.5 rounded border border-[var(--border-color)] bg-[var(--bg-body)] font-mono text-[10px] text-[var(--accent)]">
                    Current: v{INKMD_VERSION}
                  </span>
                </div>

                <div className="space-y-4">
                  {CHANGELOG_ENTRIES.map((entry) => (
                    <article
                      key={entry.version}
                      className="rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] p-4 space-y-3"
                    >
                      <div className="flex flex-wrap items-center justify-between gap-2 border-b border-[var(--border-color)] pb-2.5">
                        <div className="flex items-center gap-2">
                          <span className="font-mono text-xs font-bold text-[var(--heading-color)]">
                            v{entry.version}
                          </span>
                          {entry.isLatest && (
                            <span className="px-1.5 py-0.5 rounded text-[10px] font-mono uppercase bg-[var(--selection)] text-[var(--accent)] border border-[var(--accent)]/40">
                              Latest
                            </span>
                          )}
                        </div>
                        <span className="font-mono text-[11px] text-[var(--text-muted)]">
                          {entry.date}
                        </span>
                      </div>

                      <div>
                        <h3 className="text-xs font-semibold text-[var(--heading-color)]">
                          {entry.title}
                        </h3>
                        <p className="text-[11px] text-[var(--text-secondary)] mt-1 leading-relaxed">
                          {entry.summary}
                        </p>
                      </div>

                      <div className="space-y-2.5">
                        {entry.sections.map((section) => (
                          <div key={section.category} className="space-y-1.5">
                            <span
                              className={`inline-block px-2 py-0.5 rounded border text-[10px] font-mono font-semibold uppercase tracking-wide ${CATEGORY_BADGE_STYLES[section.category]}`}
                            >
                              {section.category}
                            </span>
                            <ul className="space-y-1 pl-4 list-disc text-[11px] text-[var(--text-secondary)] leading-relaxed">
                              {section.items.map((item, idx) => (
                                <li key={idx}>{item}</li>
                              ))}
                            </ul>
                          </div>
                        ))}
                      </div>
                    </article>
                  ))}
                </div>
              </section>
            )}
          </div>
        </div>
      </div>
    </div>
  );
};
