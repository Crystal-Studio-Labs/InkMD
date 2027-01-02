import React, { useMemo, useState } from 'react';
import { FolderOpen, Plus, Trash2, FileText, X, Upload, Search, Pencil } from 'lucide-react';
import type { InkDocument } from './localStore';
import { ConfirmDialog, PromptDialog } from '../../components/InAppDialog';

interface FilesSidebarProps {
  documents: InkDocument[];
  activeDocId: string;
  onSelect: (id: string) => void;
  onCreate: () => void;
  onRename: (id: string, nextTitle: string) => void;
  onDelete: (id: string) => void;
  onOpenDiskFile: () => void;
  onClose: () => void;
}

export const FilesSidebar: React.FC<FilesSidebarProps> = ({
  documents,
  activeDocId,
  onSelect,
  onCreate,
  onRename,
  onDelete,
  onOpenDiskFile,
  onClose,
}) => {
  const [search, setSearch] = useState('');
  const [renamingDoc, setRenamingDoc] = useState<InkDocument | null>(null);
  const [deletingDoc, setDeletingDoc] = useState<InkDocument | null>(null);

  const filtered = useMemo(() => {
    const q = search.trim().toLowerCase();
    if (!q) return documents;
    return documents.filter(
      (d) =>
        d.title.toLowerCase().includes(q) ||
        d.content.toLowerCase().includes(q)
    );
  }, [documents, search]);

  return (
    <aside className="no-print w-64 shrink-0 border-r border-[var(--border-color)] bg-[var(--bg-panel)] flex flex-col h-full">
      <div className="flex items-center justify-between px-3 py-2.5 border-b border-[var(--border-color)] bg-[var(--bg-body)]">
        <div className="flex items-center gap-2 text-xs font-semibold uppercase tracking-wider text-[var(--heading-color)]">
          <FolderOpen size={14} className="text-[var(--accent)]" />
          <span>Vault ({documents.length})</span>
        </div>
        <div className="flex items-center gap-1">
          <button
            type="button"
            onClick={onOpenDiskFile}
            className="p-1.5 rounded hover:bg-[var(--bg-hover)] text-[var(--text-secondary)] hover:text-[var(--heading-color)]"
            title="Open Local .md File"
            aria-label="Open Local .md File"
          >
            <Upload size={14} />
          </button>
          <button
            type="button"
            onClick={onCreate}
            className="p-1.5 rounded hover:bg-[var(--bg-hover)] text-[var(--accent)]"
            title="New Note"
            aria-label="New Note"
          >
            <Plus size={15} />
          </button>
          <button
            type="button"
            onClick={onClose}
            className="p-1.5 rounded hover:bg-[var(--bg-hover)] text-[var(--text-secondary)] hover:text-[var(--heading-color)]"
            title="Close Vault"
            aria-label="Close Vault"
          >
            <X size={14} />
          </button>
        </div>
      </div>

      <div className="p-2 border-b border-[var(--border-color)]">
        <div className="flex items-center gap-2 bg-[var(--bg-body)] border border-[var(--border-color)] rounded px-2 py-1 focus-within:border-[var(--accent)]">
          <Search size={12} className="text-[var(--text-muted)]" />
          <input
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="Filter notes..."
            className="w-full bg-transparent text-xs text-[var(--text-primary)] placeholder:text-[var(--text-muted)] focus:outline-none"
          />
        </div>
      </div>

      <div className="flex-1 overflow-y-auto p-1.5 space-y-1">
        {filtered.length === 0 ? (
          <p className="text-xs text-[var(--text-muted)] text-center py-6">No matching notes</p>
        ) : (
          filtered.map((doc) => {
            const isActive = doc.id === activeDocId;
            return (
              <div
                key={doc.id}
                onClick={() => onSelect(doc.id)}
                className={`group flex items-center justify-between px-2.5 py-2 rounded cursor-pointer border transition-colors ${
                  isActive
                    ? 'bg-[var(--bg-hover)] border-[var(--accent)] text-[var(--heading-color)]'
                    : 'border-transparent text-[var(--text-secondary)] hover:bg-[var(--bg-hover)] hover:text-[var(--heading-color)]'
                }`}
              >
                <div className="flex items-center gap-2 min-w-0">
                  <FileText
                    size={13}
                    className={isActive ? 'text-[var(--accent)] shrink-0' : 'text-[var(--text-muted)] shrink-0'}
                  />
                  <div className="min-w-0">
                    <div className="text-xs font-mono truncate">{doc.title || 'untitled'}.md</div>
                    <div className="text-[10px] text-[var(--text-muted)]">
                      {new Date(doc.updatedAt).toLocaleDateString()}
                    </div>
                  </div>
                </div>
                <div className="flex items-center gap-0.5 shrink-0">
                  <button
                    type="button"
                    onClick={(e) => {
                      e.stopPropagation();
                      setRenamingDoc(doc);
                    }}
                    className="p-1.5 rounded hover:bg-[var(--bg-body)] text-[var(--text-muted)] hover:text-[var(--heading-color)] transition-colors"
                    title="Rename Note"
                    aria-label={`Rename ${doc.title || 'untitled'}.md`}
                  >
                    <Pencil size={12} />
                  </button>
                  <button
                    type="button"
                    onClick={(e) => {
                      e.stopPropagation();
                      setDeletingDoc(doc);
                    }}
                    className="p-1.5 rounded hover:bg-[var(--bg-body)] text-[var(--text-muted)] hover:text-red-500 transition-colors"
                    title="Delete Note"
                    aria-label={`Delete ${doc.title || 'untitled'}.md`}
                  >
                    <Trash2 size={12} />
                  </button>
                </div>
              </div>
            );
          })
        )}
      </div>

      <PromptDialog
        isOpen={renamingDoc !== null}
        title="Rename Note"
        label="New filename (without .md)"
        initialValue={renamingDoc?.title ?? ''}
        placeholder="note-title"
        submitLabel="Rename"
        onSubmit={(next) => {
          if (renamingDoc) {
            onRename(renamingDoc.id, next);
          }
          setRenamingDoc(null);
        }}
        onCancel={() => setRenamingDoc(null)}
      />

      <ConfirmDialog
        isOpen={deletingDoc !== null}
        title="Delete Note"
        message={`Delete "${deletingDoc?.title || 'untitled'}.md" from your vault?`}
        confirmLabel="Delete"
        destructive
        onConfirm={() => {
          if (deletingDoc) {
            onDelete(deletingDoc.id);
          }
          setDeletingDoc(null);
        }}
        onCancel={() => setDeletingDoc(null)}
      />
    </aside>
  );
};
