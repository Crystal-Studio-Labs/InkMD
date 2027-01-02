import React, { useEffect, useState } from 'react';
import {
  Settings,
  X,
  Palette,
  Type,
  FolderKanban,
  Bell,
  History,
  Check,
  FilePlus2,
  Cloud,
  Database,
  Keyboard,
  Sun,
  Moon,
  Monitor,
} from 'lucide-react';
import {
  DARK_THEMES,
  INK_THEMES,
  LIGHT_THEMES,
  type InkTheme,
} from '../../core/theme';
import {
  CHANGELOG_ENTRIES,
  INKMD_VERSION,
  type ChangelogCategory,
} from '../../core/changelog';
import type { NotificationPrefs } from '../../core/notifications';

export type SettingsTab = 'appearance' | 'editor' | 'workspace' | 'notifications' | 'changelog';

interface SettingsModalProps {
  isOpen: boolean;
  theme: InkTheme;
  followSystem?: boolean;
  fontSize: number;
  lineHeight?: number;
  showLineNumbers: boolean;
  syncScroll: boolean;
  docCount: number;
  driveConnected?: boolean;
  notificationPrefs?: NotificationPrefs;
  initialTab?: SettingsTab;
  onClose: () => void;
  onChangeTheme: (theme: InkTheme) => void;
  onToggleFollowSystem?: (enabled: boolean) => void;
  onChangeFontSize: (size: number) => void;
  onChangeLineHeight?: (lh: number) => void;
  onToggleLineNumbers: () => void;
  onToggleSyncScroll: () => void;
  onChangeNotificationPrefs?: (prefs: NotificationPrefs) => void;
  onRequestOsAlerts?: () => void;
  onRestoreWelcomeNote: () => void;
  onOpenDriveSync?: () => void;
}

const TABS: Array<{ id: SettingsTab; label: string; icon: React.ReactNode }> = [
  { id: 'appearance', label: 'Appearance', icon: <Palette size={15} /> },
  { id: 'editor', label: 'Editor', icon: <Type size={15} /> },
  { id: 'workspace', label: 'Workspace', icon: <FolderKanban size={15} /> },
  { id: 'notifications', label: 'Notifications', icon: <Bell size={15} /> },
  { id: 'changelog', label: 'Changelog', icon: <History size={15} /> },
];

const CATEGORY_BADGE_STYLES: Record<ChangelogCategory, string> = {
  Added: 'border-emerald-500/35 bg-emerald-500/10 text-emerald-500',
  Changed: 'border-sky-500/35 bg-sky-500/10 text-sky-500',
  Fixed: 'border-amber-500/35 bg-amber-500/10 text-amber-500',
  Security: 'border-purple-500/35 bg-purple-500/10 text-purple-500',
};

const DEFAULT_NOTIF_PREFS: NotificationPrefs = {
  driveSync: true,
  appUpdates: true,
  osAlerts: false,
};

export const SettingsModal: React.FC<SettingsModalProps> = ({
  isOpen,
  theme,
  followSystem = false,
  fontSize,
  lineHeight = 1.75,
  showLineNumbers,
  syncScroll,
  docCount,
  driveConnected = false,
  notificationPrefs = DEFAULT_NOTIF_PREFS,
  initialTab = 'appearance',
  onClose,
  onChangeTheme,
  onToggleFollowSystem,
  onChangeFontSize,
  onChangeLineHeight,
  onToggleLineNumbers,
  onToggleSyncScroll,
  onChangeNotificationPrefs,
  onRequestOsAlerts,
  onRestoreWelcomeNote,
  onOpenDriveSync,
}) => {
  const [activeTab, setActiveTab] = useState<SettingsTab>(initialTab);
  const [themeGroup, setThemeGroup] = useState<'light' | 'dark'>(() =>
    DARK_THEMES.some((t) => t.id === theme) ? 'dark' : 'light'
  );

  useEffect(() => {
    if (isOpen) {
      setActiveTab(initialTab);
      setThemeGroup(DARK_THEMES.some((t) => t.id === theme) ? 'dark' : 'light');
    }
  }, [isOpen, initialTab, theme]);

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

  const activeThemeMeta = INK_THEMES.find((t) => t.id === theme) ?? INK_THEMES[0]!;
  const displayedThemes = themeGroup === 'light' ? LIGHT_THEMES : DARK_THEMES;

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
                {fontSize}px · {lineHeight.toFixed(2)} · {activeThemeMeta.isDark ? 'Dark' : 'Light'}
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
                      Choose from {LIGHT_THEMES.length} Light and {DARK_THEMES.length} Dark WCAG AA palettes.
                    </p>
                  </div>
                  <span className="px-2 py-0.5 rounded border border-[var(--border-color)] bg-[var(--bg-body)] font-mono text-[10px] uppercase tracking-wider text-[var(--text-muted)]">
                    {INK_THEMES.length} Themes
                  </span>
                </div>

                {/* Follow System Toggle */}
                <label className="rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] p-3.5 flex items-center justify-between gap-4 cursor-pointer hover:bg-[var(--bg-hover)] transition-colors">
                  <div className="flex items-center gap-2.5">
                    <Monitor size={15} className="text-[var(--accent)] shrink-0" />
                    <div>
                      <div className="font-semibold text-[var(--heading-color)]">
                        Follow System Theme
                      </div>
                      <div className="text-[11px] text-[var(--text-muted)] mt-0.5">
                        Automatically switch between your preferred Light &amp; Dark palettes using OS appearance
                      </div>
                    </div>
                  </div>
                  <input
                    type="checkbox"
                    aria-label="Follow System Theme"
                    checked={followSystem}
                    onChange={(e) => onToggleFollowSystem?.(e.target.checked)}
                    className="accent-[var(--accent)] w-4 h-4 shrink-0"
                  />
                </label>

                {/* Light / Dark Theme Group Tabs */}
                <div
                  role="tablist"
                  aria-label="Theme polarity"
                  className="inline-flex rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] p-1 gap-1"
                >
                  <button
                    type="button"
                    role="tab"
                    aria-selected={themeGroup === 'light'}
                    onClick={() => setThemeGroup('light')}
                    className={`flex items-center gap-1.5 px-3 py-1.5 rounded-md text-xs font-medium transition-colors ${
                      themeGroup === 'light'
                        ? 'bg-[var(--accent)] text-white shadow-xs'
                        : 'text-[var(--text-secondary)] hover:bg-[var(--bg-hover)]'
                    }`}
                  >
                    <Sun size={13} />
                    <span>Light ({LIGHT_THEMES.length})</span>
                  </button>
                  <button
                    type="button"
                    role="tab"
                    aria-selected={themeGroup === 'dark'}
                    onClick={() => setThemeGroup('dark')}
                    className={`flex items-center gap-1.5 px-3 py-1.5 rounded-md text-xs font-medium transition-colors ${
                      themeGroup === 'dark'
                        ? 'bg-[var(--accent)] text-white shadow-xs'
                        : 'text-[var(--text-secondary)] hover:bg-[var(--bg-hover)]'
                    }`}
                  >
                    <Moon size={13} />
                    <span>Dark ({DARK_THEMES.length})</span>
                  </button>
                </div>

                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  {displayedThemes.map((t) => {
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
                    Configure typography, line spacing, gutter visibility, and split-pane scrolling.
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

                  <div className="rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] p-4 space-y-2.5">
                    <div className="flex items-center justify-between">
                      <div>
                        <div className="font-semibold text-[var(--heading-color)]">
                          Line Height
                        </div>
                        <div className="text-[11px] text-[var(--text-muted)]">
                          Adjust comfortable reading spacing in editor &amp; preview (1.40 – 2.10)
                        </div>
                      </div>
                      <span className="px-2 py-0.5 rounded border border-[var(--border-color)] bg-[var(--bg-panel)] font-mono text-[var(--accent)] font-semibold">
                        {lineHeight.toFixed(2)}
                      </span>
                    </div>
                    <div className="flex items-center gap-3 pt-1">
                      <span className="text-[10px] font-mono text-[var(--text-muted)]">1.4</span>
                      <input
                        type="range"
                        aria-label="Line Height"
                        min={1.4}
                        max={2.1}
                        step={0.05}
                        value={lineHeight}
                        onChange={(e) => onChangeLineHeight?.(Number(e.target.value))}
                        className="flex-1 accent-[var(--accent)]"
                      />
                      <span className="text-[10px] font-mono text-[var(--text-muted)]">2.1</span>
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

            {activeTab === 'notifications' && (
              <section className="space-y-4">
                <div>
                  <h2 className="text-sm font-semibold text-[var(--heading-color)]">
                    Notifications
                  </h2>
                  <p className="text-[11px] text-[var(--text-muted)] mt-0.5">
                    Control non-blocking in-app toast alerts and optional background browser notifications.
                  </p>
                </div>

                <div className="space-y-3">
                  <label className="rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] p-4 flex items-center justify-between gap-4 cursor-pointer hover:bg-[var(--bg-hover)] transition-colors">
                    <div>
                      <div className="font-semibold text-[var(--heading-color)]">
                        Drive Sync Alerts
                      </div>
                      <div className="text-[11px] text-[var(--text-muted)] mt-0.5">
                        Show subtle toasts when background Google Drive sync succeeds, queues offline, or hits an error
                      </div>
                    </div>
                    <input
                      type="checkbox"
                      checked={notificationPrefs.driveSync}
                      onChange={(e) =>
                        onChangeNotificationPrefs?.({
                          ...notificationPrefs,
                          driveSync: e.target.checked,
                        })
                      }
                      className="accent-[var(--accent)] w-4 h-4 shrink-0"
                    />
                  </label>

                  <label className="rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] p-4 flex items-center justify-between gap-4 cursor-pointer hover:bg-[var(--bg-hover)] transition-colors">
                    <div>
                      <div className="font-semibold text-[var(--heading-color)]">
                        App / PWA Updates
                      </div>
                      <div className="text-[11px] text-[var(--text-muted)] mt-0.5">
                        Notify quietly when a newer cached version of InkMD Web is ready in the background
                      </div>
                    </div>
                    <input
                      type="checkbox"
                      checked={notificationPrefs.appUpdates}
                      onChange={(e) =>
                        onChangeNotificationPrefs?.({
                          ...notificationPrefs,
                          appUpdates: e.target.checked,
                        })
                      }
                      className="accent-[var(--accent)] w-4 h-4 shrink-0"
                    />
                  </label>

                  <label className="rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] p-4 flex items-center justify-between gap-4 cursor-pointer hover:bg-[var(--bg-hover)] transition-colors">
                    <div>
                      <div className="font-semibold text-[var(--heading-color)]">
                        OS Background Alerts
                      </div>
                      <div className="text-[11px] text-[var(--text-muted)] mt-0.5">
                        Use the Web Notification API only when this tab is hidden in the background
                      </div>
                    </div>
                    <input
                      type="checkbox"
                      checked={notificationPrefs.osAlerts}
                      onChange={(e) => {
                        if (e.target.checked && onRequestOsAlerts) {
                          onRequestOsAlerts();
                        } else {
                          onChangeNotificationPrefs?.({
                            ...notificationPrefs,
                            osAlerts: e.target.checked,
                          });
                        }
                      }}
                      className="accent-[var(--accent)] w-4 h-4 shrink-0"
                    />
                  </label>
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
