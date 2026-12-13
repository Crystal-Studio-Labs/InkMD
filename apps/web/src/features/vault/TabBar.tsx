import React from 'react';
import { FileText, Plus, X } from 'lucide-react';
import type { InkDocument } from './localStore';

interface TabBarProps {
  openTabs: InkDocument[];
  activeDocId: string;
  onSelectTab: (id: string) => void;
  onCloseTab: (id: string) => void;
  onCreateTab: () => void;
}

export const TabBar: React.FC<TabBarProps> = ({
  openTabs,
  activeDocId,
  onSelectTab,
  onCloseTab,
  onCreateTab,
}) => {
  return (
    <div className="no-print flex-none h-9 bg-[var(--bg-body)] border-b border-[var(--border-color)] px-2 flex items-center gap-1 overflow-x-auto scrollbar-hide">
      {openTabs.map((doc) => {
        const active = doc.id === activeDocId;
        return (
          <div
            key={doc.id}
            onClick={() => onSelectTab(doc.id)}
            className={`group flex items-center gap-2 px-3 py-1 rounded-t text-xs font-mono cursor-pointer border-t border-x transition-colors shrink-0 ${
              active
                ? 'bg-[var(--bg-panel)] border-[var(--border-color)] text-[var(--heading-color)] border-b-2 border-b-[var(--accent)]'
                : 'bg-transparent border-transparent text-[var(--text-secondary)] hover:bg-[var(--bg-hover)]'
            }`}
          >
            <FileText size={12} className={active ? 'text-[var(--accent)]' : 'text-[var(--text-muted)]'} />
            <span className="max-w-32 truncate">{doc.title || 'untitled'}.md</span>
            {openTabs.length > 1 && (
              <button
                type="button"
                onClick={(e) => {
                  e.stopPropagation();
                  onCloseTab(doc.id);
                }}
                className="opacity-60 hover:opacity-100 hover:text-red-400 p-0.5 rounded"
                title="Close Tab"
              >
                <X size={11} />
              </button>
            )}
          </div>
        );
      })}
      <button
        type="button"
        onClick={onCreateTab}
        className="p-1.5 rounded text-[var(--text-muted)] hover:text-[var(--accent)] hover:bg-[var(--bg-hover)] transition-colors shrink-0"
        title="New Note Tab"
      >
        <Plus size={14} />
      </button>
    </div>
  );
};
