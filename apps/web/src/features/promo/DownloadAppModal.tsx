import React, { useEffect } from 'react';
import { X, Smartphone, Monitor, Terminal, ExternalLink, HardDrive, ShieldCheck } from 'lucide-react';
import { INKMD_VERSION } from '../../core/changelog';

interface DownloadAppModalProps {
  isOpen: boolean;
  onClose: () => void;
}

const RELEASES_BASE = 'https://github.com/Crystal-Studio-Labs/InkMD/releases/latest';

export const DownloadAppModal: React.FC<DownloadAppModalProps> = ({ isOpen, onClose }) => {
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

  return (
    <div
      className="no-print fixed inset-0 z-50 flex items-center justify-center bg-black/75 backdrop-blur-xs p-4"
      onClick={onClose}
    >
      <div
        role="dialog"
        aria-modal="true"
        aria-label="Get InkMD Native App"
        className="w-full max-w-lg rounded-xl border border-[var(--border-color)] bg-[var(--bg-panel)] shadow-2xl overflow-hidden"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between px-4 py-3.5 border-b border-[var(--border-color)] bg-[var(--bg-body)]">
          <div className="flex items-center gap-2.5">
            <div className="w-8 h-8 rounded-lg border border-[var(--border-color)] bg-[var(--bg-panel)] flex items-center justify-center text-[var(--accent)] font-mono font-bold text-sm">
              &gt;_
            </div>
            <div>
              <div className="flex items-center gap-2">
                <span className="text-sm font-semibold text-[var(--heading-color)]">
                  Get InkMD Native App
                </span>
                <span className="text-[10px] font-mono px-1.5 py-0.5 rounded border border-[var(--accent)]/40 bg-[var(--accent)]/10 text-[var(--accent)]">
                  {INKMD_VERSION}
                </span>
              </div>
              <p className="text-[11px] text-[var(--text-muted)]">
                Desktop &amp; Mobile Offline Studio by Crystal Studio Labs
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="p-1 rounded hover:bg-[var(--bg-hover)] text-[var(--text-secondary)]"
            title="Close"
            aria-label="Close Download App dialog"
          >
            <X size={15} />
          </button>
        </div>

        <div className="p-5 space-y-4 text-xs text-[var(--text-secondary)]">
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
            <div className="rounded-md border border-[var(--border-color)] bg-[var(--bg-body)] p-3 flex items-start gap-2">
              <HardDrive size={15} className="text-[var(--accent)] shrink-0 mt-0.5" />
              <div>
                <div className="font-semibold text-[var(--heading-color)]">Direct .md File Editing</div>
                <p className="text-[11px] text-[var(--text-muted)] mt-0.5">
                  Open, edit &amp; save local files directly with OS <code className="font-mono">.md</code> associations.
                </p>
              </div>
            </div>
            <div className="rounded-md border border-[var(--border-color)] bg-[var(--bg-body)] p-3 flex items-start gap-2">
              <ShieldCheck size={15} className="text-emerald-500 shrink-0 mt-0.5" />
              <div>
                <div className="font-semibold text-[var(--heading-color)]">100% Offline &amp; Private</div>
                <p className="text-[11px] text-[var(--text-muted)] mt-0.5">
                  Zero telemetry, SHA-256 verified updates, and Google Drive sync.
                </p>
              </div>
            </div>
          </div>

          <div className="space-y-2">
            <a
              href={RELEASES_BASE}
              target="_blank"
              rel="noopener noreferrer"
              className="flex items-center justify-between p-3 rounded-md border border-[var(--border-color)] bg-[var(--bg-body)] hover:border-[var(--accent)] transition-colors group"
            >
              <div className="flex items-center gap-3">
                <Terminal size={18} className="text-[var(--accent)]" />
                <div>
                  <div className="font-semibold text-[var(--heading-color)]">Linux (x64)</div>
                  <div className="text-[11px] text-[var(--text-muted)]">
                    Setup Wizard (<code className="font-mono">.run</code>), AppImage, <code className="font-mono">.deb</code>, and portable <code className="font-mono">.tar.gz</code>
                  </div>
                </div>
              </div>
              <ExternalLink size={14} className="text-[var(--text-muted)] group-hover:text-[var(--accent)]" />
            </a>

            <a
              href={RELEASES_BASE}
              target="_blank"
              rel="noopener noreferrer"
              className="flex items-center justify-between p-3 rounded-md border border-[var(--border-color)] bg-[var(--bg-body)] hover:border-[var(--accent)] transition-colors group"
            >
              <div className="flex items-center gap-3">
                <Monitor size={18} className="text-[var(--accent)]" />
                <div>
                  <div className="font-semibold text-[var(--heading-color)]">Windows (x64)</div>
                  <div className="text-[11px] text-[var(--text-muted)]">
                    Setup Wizard (<code className="font-mono">Setup.exe</code>) and portable <code className="font-mono">.zip</code>
                  </div>
                </div>
              </div>
              <ExternalLink size={14} className="text-[var(--text-muted)] group-hover:text-[var(--accent)]" />
            </a>

            <a
              href={RELEASES_BASE}
              target="_blank"
              rel="noopener noreferrer"
              className="flex items-center justify-between p-3 rounded-md border border-[var(--border-color)] bg-[var(--bg-body)] hover:border-[var(--accent)] transition-colors group"
            >
              <div className="flex items-center gap-3">
                <Smartphone size={18} className="text-[var(--accent)]" />
                <div>
                  <div className="font-semibold text-[var(--heading-color)]">Android (APK)</div>
                  <div className="text-[11px] text-[var(--text-muted)]">
                    Signed <code className="font-mono">arm64-v8a</code>, <code className="font-mono">armeabi-v7a</code>, <code className="font-mono">x86_64</code> &amp; Universal APKs
                  </div>
                </div>
              </div>
              <ExternalLink size={14} className="text-[var(--text-muted)] group-hover:text-[var(--accent)]" />
            </a>
          </div>
        </div>
      </div>
    </div>
  );
};
