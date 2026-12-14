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
    <aside className="no-print w-60 shrink-0 border-r border-[var(--border-color)] bg-[var(--bg-body)] flex flex-col h-full">
      <div className="flex items-center justify-between px-3 py-2.5 border-b border-[var(--border-color)] bg-[var(--bg-panel)]">
        <div className="flex items-center gap-2 text-xs font-semibold uppercase tracking-wider text-[var(--heading-color)]">
          <ListTree size={14} className="text-[var(--accent)]" />
          <span>Outline</span>
        </div>
        <button
          type="button"
          onClick={onClose}
          className="p-1 rounded hover:bg-[var(--bg-hover)] text-[var(--text-secondary)] hover:text-[var(--heading-color)]"
          title="Close Outline"
        >
          <X size={14} />
        </button>
      </div>

      <div className="flex-1 overflow-y-auto p-2 space-y-0.5">
        {headings.length === 0 ? (
          <p className="text-xs text-[var(--text-muted)] px-2 py-4 text-center">No headings yet</p>
        ) : (
          headings.map((h, i) => (
            <button
              type="button"
              key={`${h.line}-${i}`}
              onClick={() => onSelectHeading(h)}
              style={{ paddingLeft: `${(h.level - 1) * 10 + 8}px` }}
              className="w-full text-left text-xs py-1.5 pr-2 rounded text-[var(--text-primary)] hover:bg-[var(--bg-hover)] hover:text-[var(--accent)] truncate transition-colors cursor-pointer"
              title={`Jump to line ${h.line}: ${h.text}`}
            >
              <span className="text-[var(--text-muted)] mr-1.5 font-mono text-[10px]">H{h.level}</span>
              {h.text}
            </button>
          ))
        )}
      </div>
    </aside>
  );
};
