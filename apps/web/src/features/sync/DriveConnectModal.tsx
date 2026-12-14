import React from 'react';
import { Cloud, ShieldCheck, RefreshCw, LogOut, X } from 'lucide-react';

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
        <div className="flex items-center justify-between px-4 py-3 border-b border-[var(--border-color)] bg-[var(--bg-body)]">
          <div className="flex items-center gap-2 text-sm font-semibold text-[var(--heading-color)]">
            <Cloud size={16} className="text-[var(--accent)]" />
            <span>Google Drive Cloud Sync</span>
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
