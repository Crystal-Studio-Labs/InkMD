import React, { useState } from 'react';
import { Settings, X, Palette, Type, Shield, ExternalLink, FilePlus2, RefreshCw } from 'lucide-react';
import { INK_THEMES, type InkTheme } from '../../core/theme';
import {
  WEB_APP_VERSION,
  GITHUB_RELEASES_URL,
  fetchLatestGitHubRelease,
  type WebReleaseCheckResult,
} from '../updater/githubReleaseCheck';

interface SettingsModalProps {
  isOpen: boolean;
  theme: InkTheme;
  fontSize: number;
  showLineNumbers: boolean;
  syncScroll: boolean;
  docCount: number;
  onClose: () => void;
  onChangeTheme: (theme: InkTheme) => void;
  onChangeFontSize: (size: number) => void;
  onToggleLineNumbers: () => void;
  onToggleSyncScroll: () => void;
  onRestoreWelcomeNote: () => void;
}

export const SettingsModal: React.FC<SettingsModalProps> = ({
  isOpen,
  theme,
  fontSize,
  showLineNumbers,
  syncScroll,
  docCount,
  onClose,
  onChangeTheme,
  onChangeFontSize,
  onToggleLineNumbers,
  onToggleSyncScroll,
  onRestoreWelcomeNote,
}) => {
  const [releaseState, setReleaseState] = useState<WebReleaseCheckResult | null>(null);
  const [checkingRelease, setCheckingRelease] = useState(false);

  if (!isOpen) return null;

  const handleCheckRelease = async () => {
    setCheckingRelease(true);
    const res = await fetchLatestGitHubRelease({ force: true });
    setReleaseState(res);
    setCheckingRelease(false);
  };

  return (
    <div
      className="no-print fixed inset-0 z-50 flex items-center justify-center bg-black/60 backdrop-blur-xs p-4"
      onClick={onClose}
    >
      <div
        className="w-full max-w-lg max-h-[88vh] overflow-y-auto rounded-lg border border-[var(--border-color)] bg-[var(--bg-panel)] shadow-2xl"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between px-4 py-3 border-b border-[var(--border-color)] bg-[var(--bg-body)] sticky top-0 z-10">
          <div className="flex items-center gap-2 text-sm font-semibold text-[var(--heading-color)]">
            <Settings size={16} className="text-[var(--accent)]" />
            <span>Settings &amp; About</span>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="p-1 rounded hover:bg-[var(--bg-hover)] text-[var(--text-secondary)]"
            title="Close Settings"
          >
            <X size={15} />
          </button>
        </div>

        <div className="p-5 space-y-6 text-xs text-[var(--text-secondary)]">
          {/* Color Themes */}
          <section className="space-y-2.5">
            <div className="flex items-center gap-1.5 font-semibold text-[var(--heading-color)] uppercase tracking-wider text-[11px]">
              <Palette size={13} className="text-[var(--accent)]" />
              <span>Color Theme</span>
            </div>
            <div className="grid grid-cols-2 gap-2.5">
              {INK_THEMES.map((t) => {
                const active = t.id === theme;
                return (
                  <button
                    key={t.id}
                    type="button"
                    onClick={() => onChangeTheme(t.id)}
                    className={`flex items-center gap-2.5 p-2.5 rounded-md border text-left transition-all ${
                      active
                        ? 'border-[var(--accent)] bg-[var(--bg-hover)] text-[var(--heading-color)] font-semibold'
                        : 'border-[var(--border-color)] bg-[var(--bg-body)] hover:bg-[var(--bg-hover)]'
                    }`}
                  >
                    <span
                      className="w-5 h-5 rounded-full border border-black/15 shrink-0 flex items-center justify-center"
                      style={{ backgroundColor: t.swatchBg }}
                    >
                      <span
                        className="w-2.5 h-2.5 rounded-full"
                        style={{ backgroundColor: t.swatchAccent }}
                      />
                    </span>
                    <span className="truncate">{t.label}</span>
                  </button>
                );
              })}
            </div>
          </section>

          {/* Editor Settings */}
          <section className="space-y-3 pt-2 border-t border-[var(--border-color)]">
            <div className="flex items-center gap-1.5 font-semibold text-[var(--heading-color)] uppercase tracking-wider text-[11px]">
              <Type size={13} className="text-[var(--accent)]" />
              <span>Editor</span>
            </div>

            <div className="flex items-center justify-between">
              <span>Font Size ({fontSize}px)</span>
              <input
                type="range"
                min={12}
                max={20}
                value={fontSize}
                onChange={(e) => onChangeFontSize(Number(e.target.value))}
                className="w-36 accent-[var(--accent)]"
              />
            </div>

            <label className="flex items-center justify-between cursor-pointer">
              <span>Show Line Numbers &amp; Folding</span>
              <input
                type="checkbox"
                checked={showLineNumbers}
                onChange={onToggleLineNumbers}
                className="accent-[var(--accent)] w-4 h-4"
              />
            </label>

            <label className="flex items-center justify-between cursor-pointer">
              <span>Synchronized Split Scrolling</span>
              <input
                type="checkbox"
                checked={syncScroll}
                onChange={onToggleSyncScroll}
                className="accent-[var(--accent)] w-4 h-4"
              />
            </label>
          </section>

          {/* About InkMD */}
          <section className="space-y-3 pt-3 border-t border-[var(--border-color)]">
            <div className="flex items-center gap-1.5 font-semibold text-[var(--heading-color)] uppercase tracking-wider text-[11px]">
              <Shield size={13} className="text-[var(--accent)]" />
              <span>About InkMD</span>
            </div>

            <div className="rounded-md border border-[var(--border-color)] bg-[var(--bg-body)] p-3.5 flex items-center justify-between gap-3">
              <div className="flex items-center gap-3">
                <img src="/logo.svg" alt="InkMD" className="w-10 h-10 rounded-lg" />
                <div>
                  <div className="text-sm font-bold text-[var(--heading-color)]">
                    InkMD <span className="text-[11px] font-mono font-normal text-[var(--text-muted)]">v1.0.0</span>
                  </div>
                  <div className="text-[11px] text-[var(--text-secondary)]">
                    Developed By <span className="font-semibold text-[var(--accent)]">Crystal Studio Labs</span>
                  </div>
                  <div className="text-[10px] font-mono text-[var(--text-muted)] mt-0.5">
                    {docCount} note(s) stored offline in IndexedDB
                  </div>
                </div>
              </div>
              <button
                type="button"
                onClick={() => {
                  onRestoreWelcomeNote();
                  onClose();
                }}
                className="shrink-0 inline-flex items-center gap-1.5 px-2.5 py-1.5 rounded border border-[var(--border-color)] hover:border-[var(--accent)] hover:text-[var(--accent)] text-[11px] font-medium transition-colors"
                title="Create a fresh interactive welcome guide note"
              >
                <FilePlus2 size={12} />
                <span>Sample Guide</span>
              </button>
            </div>

            <div className="rounded-md border border-[var(--border-color)] bg-[var(--bg-body)] p-3 flex items-center justify-between gap-3">
              <div className="min-w-0">
                <div className="font-semibold text-[var(--heading-color)] text-[11px]">
                  Desktop &amp; Mobile Releases (v{WEB_APP_VERSION})
                </div>
                <div className="text-[10px] font-mono text-[var(--text-muted)] truncate mt-0.5">
                  {releaseState == null
                    ? 'Check GitHub Releases for native APK / Windows / Linux builds'
                    : releaseState.status === 'error'
                    ? releaseState.errorMessage
                    : releaseState.status === 'update-available' && releaseState.release
                    ? `Latest v${releaseState.release.normalizedVersion} available on GitHub`
                    : `Up to date with GitHub v${releaseState.release?.normalizedVersion ?? WEB_APP_VERSION}`}
                </div>
              </div>
              <div className="flex items-center gap-1.5 shrink-0">
                <button
                  type="button"
                  disabled={checkingRelease}
                  onClick={handleCheckRelease}
                  className="inline-flex items-center gap-1.5 px-2.5 py-1.5 rounded border border-[var(--border-color)] hover:border-[var(--accent)] hover:text-[var(--accent)] disabled:opacity-50 text-[11px] font-medium transition-colors"
                >
                  <RefreshCw size={11} className={checkingRelease ? 'animate-spin' : ''} />
                  <span>{checkingRelease ? 'Checking' : 'Check Releases'}</span>
                </button>
              </div>
            </div>

            <div className="flex flex-wrap gap-3 text-[11px]">
              <a
                href="https://github.com/Crystal-Studio-Labs/InkMD"
                target="_blank"
                rel="noopener noreferrer"
                className="inline-flex items-center gap-1 text-[var(--accent)] hover:underline"
              >
                GitHub Repo <ExternalLink size={11} />
              </a>
              <a
                href={releaseState?.release?.htmlUrl ?? GITHUB_RELEASES_URL}
                target="_blank"
                rel="noopener noreferrer"
                className="inline-flex items-center gap-1 text-[var(--accent)] hover:underline"
              >
                Downloads {releaseState?.release ? `(v${releaseState.release.normalizedVersion})` : '(Releases)'} <ExternalLink size={11} />
              </a>
              <a
                href="https://github.com/Crystal-Studio-Labs/InkMD/blob/main/LICENSE"
                target="_blank"
                rel="noopener noreferrer"
                className="inline-flex items-center gap-1 text-[var(--accent)] hover:underline"
              >
                PolyForm Noncommercial 1.0.0 <ExternalLink size={11} />
              </a>
              <a
                href="https://github.com/Crystal-Studio-Labs/InkMD/blob/main/SECURITY.md"
                target="_blank"
                rel="noopener noreferrer"
                className="inline-flex items-center gap-1 text-[var(--accent)] hover:underline"
              >
                Security Policy <ExternalLink size={11} />
              </a>
            </div>
          </section>
        </div>
      </div>
    </div>
  );
};
