import React, { useEffect, useState } from 'react';
import { X, AlertTriangle, Pencil } from 'lucide-react';

interface ConfirmDialogProps {
  isOpen: boolean;
  title: string;
  message: string;
  confirmLabel?: string;
  cancelLabel?: string;
  destructive?: boolean;
  onConfirm: () => void;
  onCancel: () => void;
}

export const ConfirmDialog: React.FC<ConfirmDialogProps> = ({
  isOpen,
  title,
  message,
  confirmLabel = 'Confirm',
  cancelLabel = 'Cancel',
  destructive = false,
  onConfirm,
  onCancel,
}) => {
  useEffect(() => {
    if (!isOpen) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        onCancel();
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [isOpen, onCancel]);

  if (!isOpen) return null;

  return (
    <div
      className="no-print fixed inset-0 z-[70] flex items-center justify-center bg-black/65 backdrop-blur-xs p-4"
      onClick={onCancel}
    >
      <div
        role="dialog"
        aria-modal="true"
        aria-label={title}
        className="w-full max-w-sm rounded-xl border border-[var(--border-color)] bg-[var(--bg-panel)] shadow-2xl overflow-hidden"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between px-4 py-3 border-b border-[var(--border-color)] bg-[var(--bg-body)]">
          <div className="flex items-center gap-2 text-sm font-semibold text-[var(--heading-color)]">
            {destructive && <AlertTriangle size={15} className="text-red-500" />}
            <span>{title}</span>
          </div>
          <button
            type="button"
            onClick={onCancel}
            className="p-1 rounded hover:bg-[var(--bg-hover)] text-[var(--text-secondary)]"
            aria-label="Close dialog"
          >
            <X size={14} />
          </button>
        </div>
        <div className="p-4 space-y-4 text-xs text-[var(--text-secondary)]">
          <p className="leading-relaxed">{message}</p>
          <div className="flex items-center justify-end gap-2">
            <button
              type="button"
              onClick={onCancel}
              className="px-3 py-1.5 rounded-md border border-[var(--border-color)] bg-[var(--bg-body)] hover:bg-[var(--bg-hover)] text-[var(--text-primary)] font-medium transition-colors"
            >
              {cancelLabel}
            </button>
            <button
              type="button"
              autoFocus
              onClick={onConfirm}
              className={`px-3.5 py-1.5 rounded-md font-semibold text-white transition-colors ${
                destructive
                  ? 'bg-red-600 hover:bg-red-700'
                  : 'bg-[var(--accent)] hover:bg-[var(--accent-hover)]'
              }`}
            >
              {confirmLabel}
            </button>
          </div>
        </div>
      </div>
    </div>
  );
};

interface PromptDialogProps {
  isOpen: boolean;
  title: string;
  label?: string;
  initialValue: string;
  placeholder?: string;
  submitLabel?: string;
  onSubmit: (value: string) => void;
  onCancel: () => void;
}

export const PromptDialog: React.FC<PromptDialogProps> = ({
  isOpen,
  title,
  label,
  initialValue,
  placeholder,
  submitLabel = 'Save',
  onSubmit,
  onCancel,
}) => {
  const [value, setValue] = useState(initialValue);

  useEffect(() => {
    if (isOpen) {
      setValue(initialValue);
    }
  }, [isOpen, initialValue]);

  useEffect(() => {
    if (!isOpen) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        onCancel();
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [isOpen, onCancel]);

  if (!isOpen) return null;

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    const trimmed = value.trim();
    if (trimmed) {
      onSubmit(trimmed);
    }
  };

  return (
    <div
      className="no-print fixed inset-0 z-[70] flex items-center justify-center bg-black/65 backdrop-blur-xs p-4"
      onClick={onCancel}
    >
      <div
        role="dialog"
        aria-modal="true"
        aria-label={title}
        className="w-full max-w-sm rounded-xl border border-[var(--border-color)] bg-[var(--bg-panel)] shadow-2xl overflow-hidden"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between px-4 py-3 border-b border-[var(--border-color)] bg-[var(--bg-body)]">
          <div className="flex items-center gap-2 text-sm font-semibold text-[var(--heading-color)]">
            <Pencil size={14} className="text-[var(--accent)]" />
            <span>{title}</span>
          </div>
          <button
            type="button"
            onClick={onCancel}
            className="p-1 rounded hover:bg-[var(--bg-hover)] text-[var(--text-secondary)]"
            aria-label="Close dialog"
          >
            <X size={14} />
          </button>
        </div>
        <form onSubmit={handleSubmit} className="p-4 space-y-4 text-xs text-[var(--text-secondary)]">
          <div className="space-y-1.5">
            {label && <label className="block font-medium text-[var(--text-primary)]">{label}</label>}
            <input
              type="text"
              autoFocus
              value={value}
              onChange={(e) => setValue(e.target.value)}
              placeholder={placeholder}
              className="w-full rounded-md border border-[var(--border-color)] bg-[var(--bg-body)] px-3 py-2 text-xs font-mono text-[var(--text-primary)] focus:outline-none focus:border-[var(--accent)]"
            />
          </div>
          <div className="flex items-center justify-end gap-2">
            <button
              type="button"
              onClick={onCancel}
              className="px-3 py-1.5 rounded-md border border-[var(--border-color)] bg-[var(--bg-body)] hover:bg-[var(--bg-hover)] text-[var(--text-primary)] font-medium transition-colors"
            >
              Cancel
            </button>
            <button
              type="submit"
              disabled={!value.trim()}
              className="px-3.5 py-1.5 rounded-md bg-[var(--accent)] hover:bg-[var(--accent-hover)] disabled:opacity-50 font-semibold text-white transition-colors"
            >
              {submitLabel}
            </button>
          </div>
        </form>
      </div>
    </div>
  );
};

interface AlertDialogProps {
  isOpen: boolean;
  title: string;
  message: string;
  primaryLabel?: string;
  cancelLabel?: string;
  secondaryLabel?: string;
  onPrimary: () => void;
  onCancel: () => void;
  onSecondary?: () => void;
}

export const AlertDialog: React.FC<AlertDialogProps> = ({
  isOpen,
  title,
  message,
  primaryLabel = 'OK',
  cancelLabel = 'Cancel',
  secondaryLabel,
  onPrimary,
  onCancel,
  onSecondary,
}) => {
  useEffect(() => {
    if (!isOpen) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        onCancel();
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [isOpen, onCancel]);

  if (!isOpen) return null;

  return (
    <div
      className="no-print fixed inset-0 z-[75] flex items-center justify-center bg-black/65 backdrop-blur-xs p-4"
      onClick={onCancel}
    >
      <div
        role="alertdialog"
        aria-modal="true"
        aria-label={title}
        className="w-full max-w-sm rounded-xl border border-[var(--border-color)] bg-[var(--bg-panel)] shadow-2xl overflow-hidden"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between px-4 py-3 border-b border-[var(--border-color)] bg-[var(--bg-body)]">
          <div className="flex items-center gap-2 text-sm font-semibold text-[var(--heading-color)]">
            <AlertTriangle size={15} className="text-amber-500" />
            <span>{title}</span>
          </div>
          <button
            type="button"
            onClick={onCancel}
            className="p-1 rounded hover:bg-[var(--bg-hover)] text-[var(--text-secondary)]"
            aria-label="Close dialog"
          >
            <X size={14} />
          </button>
        </div>
        <div className="p-4 space-y-4 text-xs text-[var(--text-secondary)]">
          <p className="leading-relaxed">{message}</p>
          <div className="flex flex-wrap items-center justify-end gap-2">
            <button
              type="button"
              onClick={onCancel}
              className="px-3 py-1.5 rounded-md border border-[var(--border-color)] bg-[var(--bg-body)] hover:bg-[var(--bg-hover)] text-[var(--text-primary)] font-medium transition-colors"
            >
              {cancelLabel}
            </button>
            {secondaryLabel && onSecondary && (
              <button
                type="button"
                onClick={onSecondary}
                className="px-3 py-1.5 rounded-md border border-[var(--accent)]/45 bg-[var(--selection)] hover:bg-[var(--bg-hover)] text-[var(--accent)] font-medium transition-colors"
              >
                {secondaryLabel}
              </button>
            )}
            <button
              type="button"
              autoFocus
              onClick={onPrimary}
              className="px-3.5 py-1.5 rounded-md bg-[var(--accent)] hover:bg-[var(--accent-hover)] font-semibold text-white transition-colors"
            >
              {primaryLabel}
            </button>
          </div>
        </div>
      </div>
    </div>
  );
};
