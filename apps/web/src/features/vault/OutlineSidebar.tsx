import React, { useMemo } from 'react';
import { ListTree, X } from 'lucide-react';
import { extractHeadings, type HeadingItem } from '../preview/markdownExtensions';

interface OutlineSidebarProps {
  markdown: string;
  onSelectHeading: (heading: HeadingItem) => void;
  onClose: () => void;
}

export const OutlineSidebar: React.FC<OutlineSidebarProps> = ({
  markdown,
  onSelectHeading,
  onClose,
}) => {
  const headings = useMemo(() => extractHeadings(markdown), [markdown]);

  return (
    <aside className="no-print w-60 shrink-0 border-r border-[#333333] bg-[#161616] flex flex-col h-full">
      <div className="flex items-center justify-between px-3 py-2.5 border-b border-[#333333] bg-[#1a1a1a]">
        <div className="flex items-center gap-2 text-xs font-semibold uppercase tracking-wider text-gray-300">
          <ListTree size={14} className="text-orange-500" />
          <span>Outline</span>
        </div>
        <button
          type="button"
          onClick={onClose}
          className="p-1 rounded hover:bg-[#262626] text-gray-400 hover:text-white"
          title="Close Outline"
        >
          <X size={14} />
        </button>
      </div>

      <div className="flex-1 overflow-y-auto p-2 space-y-0.5">
        {headings.length === 0 ? (
          <p className="text-xs text-gray-500 px-2 py-4 text-center">No headings yet</p>
        ) : (
          headings.map((h, i) => (
            <button
              type="button"
              key={`${h.line}-${i}`}
              onClick={() => onSelectHeading(h)}
              style={{ paddingLeft: `${(h.level - 1) * 10 + 8}px` }}
              className="w-full text-left text-xs py-1.5 pr-2 rounded text-gray-300 hover:bg-[#262626] hover:text-orange-400 truncate transition-colors cursor-pointer"
              title={`Jump to line ${h.line}: ${h.text}`}
            >
              <span className="text-gray-600 mr-1.5 font-mono text-[10px]">H{h.level}</span>
              {h.text}
            </button>
          ))
        )}
      </div>
    </aside>
  );
};
