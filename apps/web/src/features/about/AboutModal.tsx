import React, { useEffect } from 'react';
import {
  Info,
  X,
  ShieldCheck,
  HardDrive,
  Lock,
  Layers,
  Cpu,
  ExternalLink,
  Download,
  FileCode2,
  Scale,
  Cloud,
} from 'lucide-react';
import { INKMD_VERSION } from '../../core/changelog';

interface AboutModalProps {
  isOpen: boolean;
  docCount?: number;
  onClose: () => void;
}

const STATIC_LINKS = [
  {
    label: 'Downloads',
    description: 'Linux, Windows & Android installers',
    href: 'https://github.com/Crystal-Studio-Labs/InkMD/releases',
    icon: <Download size={14} className="text-[var(--accent)]" />,
  },
  {
    label: 'GitHub Repo',
    description: 'Source code, issues & roadmap',
    href: 'https://github.com/Crystal-Studio-Labs/InkMD',
    icon: <FileCode2 size={14} className="text-[var(--accent)]" />,
  },
  {
    label: 'PolyForm Noncommercial 1.0.0',
    description: 'Source-available non-commercial license',
    href: 'https://github.com/Crystal-Studio-Labs/InkMD/blob/main/LICENSE',
    icon: <Scale size={14} className="text-[var(--accent)]" />,
  },
  {
    label: 'Security Policy',
    description: 'Vulnerability reporting & hardening',
    href: 'https://github.com/Crystal-Studio-Labs/InkMD/blob/main/SECURITY.md',
    icon: <ShieldCheck size={14} className="text-[var(--accent)]" />,
  },
];

export const AboutModal: React.FC<AboutModalProps> = ({
  isOpen,
  docCount,
  onClose,
}) => {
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
      className="no-print fixed inset-0 z-50 flex items-center justify-center bg-black/65 backdrop-blur-xs p-3 sm:p-4"
      onClick={onClose}
    >
      <div
        role="dialog"
        aria-modal="true"
        aria-label="About InkMD"
        className="w-full max-w-2xl max-h-[88vh] flex flex-col rounded-xl border border-[var(--border-color)] bg-[var(--bg-panel)] shadow-2xl overflow-hidden"
        onClick={(e) => e.stopPropagation()}
      >
        {/* Header */}
        <div className="flex items-center justify-between px-4 sm:px-5 py-3 border-b border-[var(--border-color)] bg-[var(--bg-body)] shrink-0">
          <div className="flex items-center gap-2 text-sm font-semibold text-[var(--heading-color)]">
            <Info size={16} className="text-[var(--accent)]" />
            <span>About InkMD</span>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="p-1.5 rounded-md hover:bg-[var(--bg-hover)] text-[var(--text-secondary)] hover:text-[var(--heading-color)] transition-colors"
            title="Close About InkMD"
            aria-label="Close About InkMD"
          >
            <X size={15} />
          </button>
        </div>

        {/* Scrollable Content */}
        <div className="flex-1 overflow-y-auto p-4 sm:p-6 space-y-5 text-xs text-[var(--text-secondary)]">
          {/* Hero Identity Card */}
          <section className="rounded-xl border border-[var(--border-color)] bg-[var(--bg-body)] p-4 sm:p-5 space-y-4">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4">
              <div className="flex items-center gap-3.5">
                <div className="w-12 h-12 rounded-xl border border-[var(--border-color)] bg-[var(--bg-panel)] flex items-center justify-center p-1.5 shrink-0">
                  <img src="/logo.svg" alt="InkMD Logo" className="w-full h-full rounded-lg" />
                </div>
                <div>
                  <div className="flex flex-wrap items-center gap-2">
                    <h2 className="text-base font-bold tracking-wide text-[var(--heading-color)]">
                      INK<span className="text-[var(--accent)]">MD</span>
                    </h2>
                    <span className="px-2 py-0.5 rounded border border-[var(--accent)]/40 bg-[var(--selection)] font-mono text-[11px] font-semibold text-[var(--accent)]">
                      v{INKMD_VERSION}
                    </span>
                    <span className="px-2 py-0.5 rounded border border-[var(--border-color)] bg-[var(--bg-panel)] font-mono text-[10px] uppercase tracking-wider text-[var(--text-muted)]">
                      Web &amp; PWA
                    </span>
                  </div>
                  <p className="text-[11px] text-[var(--text-secondary)] mt-1">
                    Developed By{' '}
                    <a
                      href="https://github.com/Crystal-Studio-Labs"
                      target="_blank"
                      rel="noopener noreferrer"
                      className="font-semibold text-[var(--accent)] hover:underline"
                    >
                      Crystal Studio Labs
                    </a>{' '}
                    ·{' '}
                    <a
                      href="https://sahooshuvranshu.is-a.dev"
                      target="_blank"
                      rel="noopener noreferrer"
                      className="text-[var(--text-primary)] hover:text-[var(--accent)] hover:underline"
                    >
                      Shuvransu Sekhar Sahoo
                    </a>
                  </p>
                </div>
              </div>

              {typeof docCount === 'number' && (
                <div className="px-3 py-1.5 rounded-md border border-[var(--border-color)] bg-[var(--bg-panel)] font-mono text-[11px] text-[var(--text-muted)] shrink-0">
                  {docCount} note{docCount === 1 ? '' : 's'} in local vault
                </div>
              )}
            </div>

            <p className="text-xs leading-relaxed text-[var(--text-secondary)] border-t border-[var(--border-color)] pt-3">
              InkMD is a source-available, local-first Modern Markdown studio engineered for
              typography, speed, and complete user data ownership across Web, Desktop, and Mobile.
            </p>
          </section>

          {/* Architecture & Local-First Privacy Breakdown */}
          <section className="space-y-2.5">
            <div className="flex items-center gap-1.5 font-semibold text-[var(--heading-color)] uppercase tracking-wider text-[11px]">
              <Layers size={13} className="text-[var(--accent)]" />
              <span>Architecture &amp; Local-First Privacy</span>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              <div className="rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] p-3.5 space-y-1.5">
                <div className="flex items-center gap-2 font-semibold text-[var(--heading-color)]">
                  <HardDrive size={14} className="text-[var(--accent)] shrink-0" />
                  <span>Zero-Backend IndexedDB Vault</span>
                </div>
                <p className="text-[11px] text-[var(--text-muted)] leading-relaxed">
                  Notes stay inside your browser&apos;s IndexedDB database or local disk files via the
                  File System Access API. Crystal Studio Labs runs no note servers, accounts, or analytics.
                </p>
              </div>

              <div className="rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] p-3.5 space-y-1.5">
                <div className="flex items-center gap-2 font-semibold text-[var(--heading-color)]">
                  <Cpu size={14} className="text-[var(--accent)] shrink-0" />
                  <span>Client-Side Editor &amp; Renderer</span>
                </div>
                <p className="text-[11px] text-[var(--text-muted)] leading-relaxed">
                  Built on CodeMirror 6, remark/rehype GFM pipelines, KaTeX math typesetting, lazy Mermaid
                  SVG diagrams, Obsidian callouts, and 9 WCAG AA themes (4 Light + 5 Dark).
                </p>
              </div>

              <div className="rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] p-3.5 space-y-1.5">
                <div className="flex items-center gap-2 font-semibold text-[var(--heading-color)]">
                  <Lock size={14} className="text-[var(--accent)] shrink-0" />
                  <span>Hardened Rendering Guards</span>
                </div>
                <p className="text-[11px] text-[var(--text-muted)] leading-relaxed">
                  Enforces Mermaid strict sandboxing, safe link protocol allowlisting to block{' '}
                  <code className="font-mono text-[var(--text-primary)]">javascript:</code> /{' '}
                  <code className="font-mono text-[var(--text-primary)]">data:</code> payloads, and
                  path-sanitized HTML/Markdown exports.
                </p>
              </div>

              <div className="rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] p-3.5 space-y-1.5">
                <div className="flex items-center gap-2 font-semibold text-[var(--heading-color)]">
                  <Cloud size={14} className="text-emerald-500 shrink-0" />
                  <span>Least-Privilege Drive Sync (drive.file)</span>
                </div>
                <p className="text-[11px] text-[var(--text-muted)] leading-relaxed">
                  Optional two-way Google Drive sync requests only the scoped{' '}
                  <code className="font-mono text-[var(--accent)]">drive.file</code> permission, confining
                  access strictly to your dedicated <code className="font-mono text-[var(--text-primary)]">InkMD/</code>{' '}
                  folder with conflict-safe hash reconciliation.
                </p>
              </div>
            </div>
          </section>

          {/* Static Project & Policy Links */}
          <section className="space-y-2.5">
            <div className="flex items-center gap-1.5 font-semibold text-[var(--heading-color)] uppercase tracking-wider text-[11px]">
              <ExternalLink size={13} className="text-[var(--accent)]" />
              <span>Links &amp; Documentation</span>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
              {STATIC_LINKS.map((link) => (
                <a
                  key={link.label}
                  href={link.href}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="group flex items-center justify-between gap-3 rounded-lg border border-[var(--border-color)] bg-[var(--bg-body)] px-3.5 py-2.5 hover:border-[var(--accent)] hover:bg-[var(--bg-hover)] transition-colors"
                >
                  <div className="flex items-center gap-2.5 min-w-0">
                    <span className="shrink-0">{link.icon}</span>
                    <div className="min-w-0">
                      <div className="font-semibold text-[var(--heading-color)] group-hover:text-[var(--accent)] transition-colors truncate">
                        {link.label}
                      </div>
                      <div className="text-[10px] text-[var(--text-muted)] truncate">
                        {link.description}
                      </div>
                    </div>
                  </div>
                  <ExternalLink
                    size={12}
                    className="text-[var(--text-muted)] group-hover:text-[var(--accent)] shrink-0"
                  />
                </a>
              ))}
            </div>
          </section>

          {/* Legal Links (plain text only — no external scripts/badges) */}
          <div className="flex flex-wrap items-center justify-center gap-3 pt-2 border-t border-[var(--border-color)] text-[11px] font-mono text-[var(--text-muted)]">
            <a
              href="/privacy"
              className="hover:text-[var(--accent)] hover:underline transition-colors"
            >
              Privacy Policy
            </a>
            <span aria-hidden="true">·</span>
            <a
              href="/terms"
              className="hover:text-[var(--accent)] hover:underline transition-colors"
            >
              Terms
            </a>
            <span aria-hidden="true">·</span>
            <a
              href="/dmca"
              className="hover:text-[var(--accent)] hover:underline transition-colors"
            >
              DMCA
            </a>
          </div>
        </div>
      </div>
    </div>
  );
};
