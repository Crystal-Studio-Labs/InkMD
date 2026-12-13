import React, { useState } from 'react';
import { FolderOpen, Plus, Trash2, FileText, X, Upload, Search } from 'lucide-react';
import type { InkDocument } from '../lib/localStore';

interface FilesSidebarProps {
  documents: InkDocument[];
  activeDocId: string;
  onSelect: (id: string) => void;
  onCreate: () => void;
  onDelete: (id: string) => void;
  onOpenDiskFile: () => void;
  onClose: () => void;
}

export const FilesSidebar: React.FC<FilesSidebarProps> = ({
  documents,
  activeDocId,
  onSelect,
  onCreate,
  onDelete,
  onOpenDiskFile,
  onClose,
}) => {
  const [search, setSearch] = useState('');

  const filtered = documents.filter((d) =>
    d.title.toLowerCase().includes(search.toLowerCase()) ||
    d.content.toLowerCase().includes(search.toLowerCase())
  );

  return (
    <aside className="no-print w-64 shrink-0 border-r border-[#333333] bg-[#161616] flex flex-col h-full">
      <div className="flex items-center justify-between px-3 py-2.5 border-b border-[#333333] bg-[#1a1a1a]">
        <div className="flex items-center gap-2 text-xs font-semibold uppercase tracking-wider text-gray-300">
          <FolderOpen size={14} className="text-orange-500" />
          <span>Vault ({documents.length})</span>
        </div>
        <div className="flex items-center gap-1">
          <button
            type="button"
            onClick={onOpenDiskFile}
            className="p-1 rounded hover:bg-[#262626] text-gray-400 hover:text-white"
            title="Open Local .md File"
          >
            <Upload size={14} />
          </button>
          <button
            type="button"
            onClick={onCreate}
            className="p-1 rounded hover:bg-[#262626] text-orange-500 hover:text-orange-400"
            title="New Note"
          >
            <Plus size={15} />
          </button>
          <button
            type="button"
            onClick={onClose}
            className="p-1 rounded hover:bg-[#262626] text-gray-400 hover:text-white"
            title="Close Vault"
          >
            <X size={14} />
          </button>
        </div>
      </div>

      <div className="p-2 border-b border-[#262626]">
        <div className="flex items-center gap-2 bg-[#121212] border border-[#333333] rounded px-2 py-1 focus-within:border-orange-500/50">
          <Search size={12} className="text-gray-500" />
          <input
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="Filter notes..."
            className="w-full bg-transparent text-xs text-gray-200 placeholder-gray-600 focus:outline-none"
          />
        </div>
      </div>

      <div className="flex-1 overflow-y-auto p-1.5 space-y-1">
        {filtered.length === 0 ? (
          <p className="text-xs text-gray-500 text-center py-6">No matching notes</p>
        ) : (
          filtered.map((doc) => {
            const isActive = doc.id === activeDocId;
            return (
              <div
                key={doc.id}
                onClick={() => onSelect(doc.id)}
                className={`group flex items-center justify-between px-2.5 py-2 rounded cursor-pointer border transition-colors ${
                  isActive
                    ? 'bg-[#262626] border-orange-500/40 text-white'
                    : 'border-transparent text-gray-400 hover:bg-[#1f1f1f] hover:text-gray-200'
                }`}
              >
                <div className="flex items-center gap-2 min-w-0">
                  <FileText size={13} className={isActive ? 'text-orange-500 shrink-0' : 'text-gray-500 shrink-0'} />
                  <div className="min-w-0">
                    <div className="text-xs font-mono truncate">{doc.title || 'untitled'}.md</div>
                    <div className="text-[10px] text-gray-600">
                      {new Date(doc.updatedAt).toLocaleDateString()}
                    </div>
                  </div>
                </div>
                {documents.length > 1 && (
                  <button
                    type="button"
                    onClick={(e) => {
                      e.stopPropagation();
                      onDelete(doc.id);
                    }}
                    className="opacity-0 group-hover:opacity-100 p-1 rounded hover:bg-[#333333] text-gray-500 hover:text-red-400 transition-opacity"
                    title="Delete Note"
                  >
                    <Trash2 size={12} />
                  </button>
                )}
              </div>
            );
          })
        )}
      </div>
    </aside>
  );
};
