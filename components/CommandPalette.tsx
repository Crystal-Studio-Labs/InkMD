import React, { useEffect, useState } from 'react';
import { Search, Command } from 'lucide-react';

export interface CommandAction {
  id: string;
  label: string;
  category?: string;
  shortcut?: string;
  run: () => void;
}

interface CommandPaletteProps {
  isOpen: boolean;
  onClose: () => void;
  actions: CommandAction[];
}

export const CommandPalette: React.FC<CommandPaletteProps> = ({ isOpen, onClose, actions }) => {
  const [query, setQuery] = useState('');
  const [selectedIndex, setSelectedIndex] = useState(0);

  const filtered = actions.filter((a) =>
    `${a.category ?? ''} ${a.label}`.toLowerCase().includes(query.toLowerCase())
  );

  useEffect(() => {
    if (isOpen) {
      setQuery('');
      setSelectedIndex(0);
    }
  }, [isOpen]);

  useEffect(() => {
    setSelectedIndex(0);
  }, [query]);

  if (!isOpen) return null;

  const handleKeyDown = (e: React.KeyboardEvent) => {
    if (e.key === 'ArrowDown') {
      e.preventDefault();
      setSelectedIndex((prev) => (filtered.length ? (prev + 1) % filtered.length : 0));
    } else if (e.key === 'ArrowUp') {
      e.preventDefault();
      setSelectedIndex((prev) =>
        filtered.length ? (prev - 1 + filtered.length) % filtered.length : 0
      );
    } else if (e.key === 'Enter' && filtered[selectedIndex]) {
      e.preventDefault();
      filtered[selectedIndex].run();
      onClose();
    } else if (e.key === 'Escape') {
      e.preventDefault();
      onClose();
    }
  };

  return (
    <div
      className="no-print fixed inset-0 z-50 flex items-start justify-center pt-20 bg-black/75 backdrop-blur-xs"
      onClick={onClose}
    >
      <div
        className="w-full max-w-lg rounded-lg border border-[#333333] bg-[#1a1a1a] shadow-2xl overflow-hidden"
        onClick={(e) => e.stopPropagation()}
        onKeyDown={handleKeyDown}
      >
        <div className="flex items-center gap-2.5 px-4 py-3 border-b border-[#333333] bg-[#121212]">
          <Search size={15} className="text-orange-500" />
          <input
            autoFocus
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder="Search commands, templates, exports..."
            className="w-full bg-transparent text-sm text-gray-100 placeholder:text-gray-500 focus:outline-none"
          />
          <span className="flex items-center gap-1 text-[10px] font-mono text-gray-500 border border-[#333333] rounded px-1.5 py-0.5">
            <Command size={10} />K
          </span>
        </div>

        <div className="max-h-80 overflow-y-auto p-1.5">
          {filtered.length === 0 ? (
            <div className="py-8 text-center text-xs text-gray-500">No matching commands</div>
          ) : (
            filtered.map((action, idx) => {
              const active = idx === selectedIndex;
              return (
                <button
                  type="button"
                  key={action.id}
                  onMouseEnter={() => setSelectedIndex(idx)}
                  onClick={() => {
                    action.run();
                    onClose();
                  }}
                  className={`w-full flex items-center justify-between px-3 py-2 text-left text-sm rounded transition-colors ${
                    active
                      ? 'bg-[#262626] text-orange-400'
                      : 'text-gray-300 hover:bg-[#262626]'
                  }`}
                >
                  <div className="flex items-center gap-2">
                    {action.category && (
                      <span className="text-[10px] font-mono uppercase px-1.5 py-0.5 rounded bg-[#121212] text-gray-500 border border-[#333333]">
                        {action.category}
                      </span>
                    )}
                    <span>{action.label}</span>
                  </div>
                  {action.shortcut && (
                    <span className="text-[11px] font-mono text-gray-500">{action.shortcut}</span>
                  )}
                </button>
              );
            })
          )}
        </div>
      </div>
    </div>
  );
};
