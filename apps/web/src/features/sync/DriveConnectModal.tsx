import React from 'react';
import { ShieldCheck, RefreshCw, LogOut, X } from 'lucide-react';

const GoogleDriveLogo: React.FC<{ size?: number }> = ({ size = 22 }) => (
  <svg
    width={size}
    height={size}
    viewBox="0 0 87.3 78"
    xmlns="http://www.w3.org/2000/svg"
    aria-hidden="true"
  >
    <path
      d="m6.6 66.85 3.85 6.65c.8 1.4 1.95 2.5 3.3 3.3l13.75-23.8h-27.5c0 1.55.4 3.1 1.2 4.5z"
      fill="#0066da"
    />
    <path
      d="m43.65 25-13.75-23.8c-1.35.8-2.5 1.9-3.3 3.3l-25.4 44a9.06 9.06 0 0 0 -1.2 4.5h27.5z"
      fill="#00ac47"
    />
    <path
      d="m73.55 76.8c1.35-.8 2.5-1.9 3.3-3.3l1.6-2.75 7.65-13.25c.8-1.4 1.2-2.95 1.2-4.5h-27.502l5.852 11.5z"
      fill="#ea4335"
    />
    <path
      d="m43.65 25 13.75-23.8c-1.35-.8-2.9-1.2-4.5-1.2h-18.5c-1.6 0-3.15.45-4.5 1.2z"
      fill="#00832d"
    />
    <path
      d="m59.8 53h-32.3l-13.75 23.8c1.35.8 2.9 1.2 4.5 1.2h50.8c1.6 0 3.15-.45 4.5-1.2z"
      fill="#2684fc"
    />
    <path
      d="m73.4 26.5-12.7-22c-.8-1.4-1.95-2.5-3.3-3.3l-13.75 23.8 16.15 28h27.45c0-1.55-.4-3.1-1.2-4.5z"
      fill="#ffba00"
    />
  </svg>
);

interface DriveConnectModalProps {
  isOpen: boolean;
  connected: boolean;
  syncStatus: 'idle' | 'syncing' | 'synced' | 'error';
  message?: string;
  hasClientId: boolean;
  onClose: () => void;
  onSync: () => void;
  onDisconnect: () => void;
}

export const DriveConnectModal: React.FC<DriveConnectModalProps> = ({
  isOpen,
  connected,
  syncStatus,
  message,
  hasClientId,
  onClose,
  onSync,
  onDisconnect,
}) => {
  if (!isOpen) return null;

  return (
    <div
      className="no-print fixed inset-0 z-50 flex items-center justify-center bg-black/75 backdrop-blur-xs p-4"
      onClick={onClose}
    >
      <div
        className="w-full max-w-md rounded-lg border border-[var(--border-color)] bg-[var(--bg-panel)] shadow-2xl overflow-hidden"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between px-4 py-3.5 border-b border-[var(--border-color)] bg-[var(--bg-body)]">
          <div className="flex items-center gap-2.5">
            <div className="w-8 h-8 rounded-lg border border-[var(--border-color)] bg-[var(--bg-panel)] flex items-center justify-center shadow-xs">
              <GoogleDriveLogo size={18} />
            </div>
            <div>
              <div className="flex items-center gap-2">
                <span className="text-sm font-semibold text-[var(--heading-color)]">
                  Google Drive Sync
                </span>
                <span
                  className={`text-[10px] font-mono px-1.5 py-0.5 rounded border ${
                    connected
                      ? 'border-emerald-500/40 bg-emerald-500/10 text-emerald-500'
                      : 'border-[var(--border-color)] bg-[var(--bg-panel)] text-[var(--text-muted)]'
                  }`}
                >
                  {connected ? 'Connected' : 'Not Connected'}
                </span>
              </div>
              <p className="text-[11px] text-[var(--text-muted)]">
                Two-way Markdown vault backup
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="p-1 rounded hover:bg-[var(--bg-hover)] text-[var(--text-secondary)]"
            title="Close"
          >
            <X size={15} />
          </button>
        </div>

        <div className="p-5 space-y-4 text-xs text-[var(--text-secondary)]">
          <div className="rounded-md border border-[var(--border-color)] bg-[var(--bg-body)] p-3 flex items-start gap-2.5">
            <ShieldCheck size={18} className="text-emerald-500 shrink-0 mt-0.5" />
            <div className="space-y-1">
              <div className="font-semibold text-[var(--heading-color)]">Least-Privilege Privacy (`drive.file`)</div>
              <p className="leading-relaxed">
                InkMD only accesses `.md` files inside its own dedicated <code className="text-[var(--accent)]">InkMD/</code> folder on your Google Drive. Your other Drive files are never visible or accessible.
              </p>
            </div>
          </div>

          {!hasClientId && (
            <div className="rounded-md border border-[var(--accent)]/40 bg-[var(--accent)]/10 p-3 text-[var(--accent)]">
              Set <code className="font-mono">VITE_GOOGLE_CLIENT_ID</code> in <code className="font-mono">apps/web/.env</code> to enable Google OAuth sign-in on self-hosted instances.
            </div>
          )}

          {message && (
            <div
              className={`rounded-md border p-2.5 font-mono ${
                syncStatus === 'error'
                  ? 'border-red-500/40 bg-red-500/10 text-red-400'
                  : syncStatus === 'synced'
                  ? 'border-emerald-500/40 bg-emerald-500/10 text-emerald-400'
                  : 'border-[var(--border-color)] bg-[var(--bg-body)] text-[var(--text-primary)]'
              }`}
            >
              {message}
            </div>
          )}

          <div className="flex items-center justify-end gap-2 pt-2">
            {connected && (
              <button
                type="button"
                onClick={onDisconnect}
                className="flex items-center gap-1.5 px-3 py-2 rounded border border-red-500/30 text-red-400 hover:bg-red-500/10 font-medium transition-colors"
              >
                <LogOut size={13} />
                <span>Disconnect</span>
              </button>
            )}
            <button
              type="button"
              disabled={syncStatus === 'syncing'}
              onClick={onSync}
              className="flex items-center gap-1.5 px-4 py-2 rounded bg-[var(--accent)] hover:bg-[var(--accent-hover)] disabled:opacity-50 text-white font-semibold transition-colors"
            >
              <RefreshCw size={13} className={syncStatus === 'syncing' ? 'animate-spin' : ''} />
              <span>{connected ? 'Sync Now' : 'Sign in with Google Drive'}</span>
            </button>
          </div>
        </div>
      </div>
    </div>
  );
};
