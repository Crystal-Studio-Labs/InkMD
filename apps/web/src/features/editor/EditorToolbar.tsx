import React from 'react';
import {
  Bold, Italic, Strikethrough, Code,
  Heading1, Heading2, Heading3,
  List, ListOrdered, CheckSquare,
  Link as LinkIcon, Image as ImageIcon,
  Quote, Minus, Table as TableIcon,
  Trash2, Copy, Check, Terminal,
  Undo, Redo, Calendar, Clock,
  Maximize2, Link2, Columns2, Eye, Edit3
} from 'lucide-react';
import { IconBtn } from '../../components/IconBtn';
import type { CodeMirrorEditorHandle } from './CodeMirrorEditor';
import { getCurrentDate, getCurrentTime, TABLE_TEMPLATE } from './markdownUtils';

export type ViewMode = 'split' | 'editor' | 'preview';

interface EditorToolbarProps {
  editorRef: React.RefObject<CodeMirrorEditorHandle | null>;
  viewMode: ViewMode;
  onChangeViewMode: (mode: ViewMode) => void;
  syncScroll: boolean;
  onToggleSyncScroll: () => void;
  copied: boolean;
  onCopy: () => void;
  onClear: () => void;
  onEnterZen: () => void;
}

export const EditorToolbar: React.FC<EditorToolbarProps> = ({
  editorRef,
  viewMode,
  onChangeViewMode,
  syncScroll,
  onToggleSyncScroll,
  copied,
  onCopy,
  onClear,
  onEnterZen,
}) => {
  return (
    <div className="no-print flex-none bg-[var(--bg-panel)] border-b border-[var(--border-color)] py-1.5 px-2.5 sm:px-4 flex items-center gap-2">
      <div className="flex-1 min-w-0 flex items-center gap-2.5 overflow-x-auto scrollbar-hide">
        <div className="flex items-center bg-[var(--bg-body)] rounded border border-[var(--border-color)] p-0.5 shrink-0">
          <IconBtn onClick={() => editorRef.current?.undo()} icon={<Undo size={16} />} label="Undo (Ctrl+Z)" />
          <IconBtn onClick={() => editorRef.current?.redo()} icon={<Redo size={16} />} label="Redo (Ctrl+Y)" />
        </div>

        <div className="flex items-center gap-0.5 shrink-0">
          <IconBtn onClick={() => editorRef.current?.insertSyntax('**', '**', 'bold')} icon={<Bold size={17} />} label="Bold (Ctrl+B)" />
          <IconBtn onClick={() => editorRef.current?.insertSyntax('*', '*', 'italic')} icon={<Italic size={17} />} label="Italic (Ctrl+I)" />
          <IconBtn onClick={() => editorRef.current?.insertSyntax('~~', '~~', 'strike')} icon={<Strikethrough size={17} />} label="Strikethrough" />
        </div>

        <div className="w-px h-5 bg-[var(--border-color)] shrink-0" />

        <div className="flex items-center gap-0.5 shrink-0">
          <IconBtn onClick={() => editorRef.current?.insertSyntax('# ', '', 'Heading 1')} icon={<Heading1 size={17} />} label="Heading 1" />
          <IconBtn onClick={() => editorRef.current?.insertSyntax('## ', '', 'Heading 2')} icon={<Heading2 size={17} />} label="Heading 2" />
          <IconBtn onClick={() => editorRef.current?.insertSyntax('### ', '', 'Heading 3')} icon={<Heading3 size={17} />} label="Heading 3" />
        </div>

        <div className="w-px h-5 bg-[var(--border-color)] shrink-0" />

        <div className="flex items-center gap-0.5 shrink-0">
          <IconBtn onClick={() => editorRef.current?.insertSyntax('- ', '', 'List item')} icon={<List size={17} />} label="Bullet List" />
          <IconBtn onClick={() => editorRef.current?.insertSyntax('1. ', '', 'List item')} icon={<ListOrdered size={17} />} label="Numbered List" />
          <IconBtn onClick={() => editorRef.current?.insertSyntax('- [ ] ', '', 'Task')} icon={<CheckSquare size={17} />} label="Task List" />
          <IconBtn onClick={() => editorRef.current?.insertSyntax('> ', '', 'Quote')} icon={<Quote size={17} />} label="Blockquote" />
        </div>

        <div className="w-px h-5 bg-[var(--border-color)] shrink-0" />

        <div className="flex items-center gap-0.5 shrink-0">
          <IconBtn onClick={() => editorRef.current?.insertSyntax('```ts\n', '\n```', '// code')} icon={<Terminal size={17} />} label="Code Block" />
          <IconBtn onClick={() => editorRef.current?.insertSyntax('`', '`', 'code')} icon={<Code size={17} />} label="Inline Code" />
          <IconBtn onClick={() => editorRef.current?.insertSyntax('[', '](https://)', 'link')} icon={<LinkIcon size={17} />} label="Link" />
          <IconBtn onClick={() => editorRef.current?.insertSyntax('![', '](https://)', 'alt')} icon={<ImageIcon size={17} />} label="Image" />
          <IconBtn onClick={() => editorRef.current?.insertSyntax(TABLE_TEMPLATE, '', '')} icon={<TableIcon size={17} />} label="Insert Table" />
          <IconBtn onClick={() => editorRef.current?.insertSyntax('\n---\n', '')} icon={<Minus size={17} />} label="Horizontal Rule" />
        </div>

        <div className="w-px h-5 bg-[var(--border-color)] shrink-0" />

        <div className="flex items-center gap-0.5 shrink-0">
          <IconBtn onClick={() => editorRef.current?.insertSyntax(getCurrentDate())} icon={<Calendar size={17} />} label="Insert Date" />
          <IconBtn onClick={() => editorRef.current?.insertSyntax(getCurrentTime())} icon={<Clock size={17} />} label="Insert Time" />
          <IconBtn
            onClick={onToggleSyncScroll}
            icon={<Link2 size={16} />}
            label={syncScroll ? 'Sync Scroll: ON' : 'Sync Scroll: OFF'}
            active={syncScroll}
          />
          <IconBtn
            onClick={onClear}
            icon={<Trash2 size={16} className="text-red-500" />}
            label="Clear Editor"
          />
          <IconBtn
            onClick={onEnterZen}
            icon={<Maximize2 size={16} />}
            label="Zen Mode"
          />
        </div>
      </div>

      {/* Pinned View Mode Switcher & Quick Copy */}
      <div className="flex items-center gap-1 shrink-0 pl-2 border-l border-[var(--border-color)]">
        <div className="flex items-center bg-[var(--bg-body)] rounded border border-[var(--border-color)] p-0.5 shrink-0">
          <IconBtn onClick={() => onChangeViewMode('editor')} icon={<Edit3 size={15} />} label="Editor Only" active={viewMode === 'editor'} />
          <IconBtn onClick={() => onChangeViewMode('split')} icon={<Columns2 size={15} />} label="Split View" active={viewMode === 'split'} className="hidden sm:flex" />
          <IconBtn onClick={() => onChangeViewMode('preview')} icon={<Eye size={15} />} label="Preview Only" active={viewMode === 'preview'} />
        </div>
        <IconBtn
          onClick={onCopy}
          icon={copied ? <Check size={16} className="text-emerald-500" /> : <Copy size={16} />}
          label="Copy Markdown"
        />
      </div>
    </div>
  );
};
