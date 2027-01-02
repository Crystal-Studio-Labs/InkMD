import React, { useSyncExternalStore } from 'react';
import { CheckCircle2, AlertTriangle, AlertCircle, Info, X } from 'lucide-react';
import {
  subscribeNotifications,
  getToasts,
  dismissNotification,
  type NotificationLevel,
} from '../core/notifications';

const LEVEL_STYLES: Record<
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

export const ToastContainer: React.FC = () => {
  const items = useSyncExternalStore(subscribeNotifications, getToasts, getToasts);

  if (items.length === 0) return null;

  return (
    <div
      aria-live="polite"
      aria-atomic="false"
      className="no-print fixed bottom-10 right-4 z-[60] flex flex-col gap-2 w-[min(22rem,calc(100vw-2rem))] pointer-events-none"
    >
      {items.map((toast) => {
        const style = LEVEL_STYLES[toast.level];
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
