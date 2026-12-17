import React, { useEffect, useImperativeHandle, useRef, forwardRef } from 'react';
import { Compartment, EditorState } from '@codemirror/state';
import {
  EditorView,
  keymap,
  lineNumbers,
  highlightActiveLineGutter,
  highlightActiveLine,
} from '@codemirror/view';
import {
  defaultKeymap,
  history,
  historyKeymap,
  indentWithTab,
  undo,
  redo,
} from '@codemirror/commands';
import { markdown } from '@codemirror/lang-markdown';
import {
  syntaxHighlighting,
  HighlightStyle,
  codeFolding,
  foldGutter,
  foldKeymap,
} from '@codemirror/language';
import { search, searchKeymap } from '@codemirror/search';
import {
  autocompletion,
  closeBrackets,
  closeBracketsKeymap,
} from '@codemirror/autocomplete';
import { tags } from '@lezer/highlight';
import { isDarkTheme, type InkTheme } from '../../core/theme';
import { slashCommandCompletion } from './slashCommands';

export interface CursorPosition {
  line: number;
  col: number;
}

export interface CodeMirrorEditorHandle {
  insertSyntax: (prefix: string, suffix?: string, placeholder?: string) => void;
  undo: () => void;
  redo: () => void;
  focus: () => void;
  scrollToLine: (line: number) => void;
  setScrollRatio: (ratio: number) => void;
}

interface CodeMirrorEditorProps {
  value: string;
  theme: InkTheme;
  fontSize?: number;
  showLineNumbers?: boolean;
  onChange: (value: string) => void;
  onCursorChange?: (pos: CursorPosition) => void;
  onScrollRatioChange?: (ratio: number) => void;
}

const darkHighlight = HighlightStyle.define([
  { tag: tags.heading, color: '#ffffff', fontWeight: '700' },
  { tag: tags.strong, color: '#f5f5f5', fontWeight: '700' },
  { tag: tags.emphasis, color: '#e5e5e5', fontStyle: 'italic' },
  { tag: tags.strikethrough, textDecoration: 'line-through', color: '#737373' },
  { tag: tags.link, color: '#f97316', textDecoration: 'underline' },
  { tag: tags.url, color: '#fb923c' },
  { tag: tags.monospace, color: '#fb923c', fontFamily: "'JetBrains Mono', monospace" },
  { tag: tags.quote, color: '#a3a3a3', fontStyle: 'italic' },
  { tag: tags.keyword, color: '#fb923c' },
  { tag: tags.string, color: '#86efac' },
  { tag: tags.comment, color: '#737373', fontStyle: 'italic' },
  { tag: tags.number, color: '#93c5fd' },
]);

const lightHighlight = HighlightStyle.define([
  { tag: tags.heading, color: '#0f172a', fontWeight: '700' },
  { tag: tags.strong, color: '#0f172a', fontWeight: '700' },
  { tag: tags.emphasis, color: '#334155', fontStyle: 'italic' },
  { tag: tags.strikethrough, textDecoration: 'line-through', color: '#64748b' },
  { tag: tags.link, color: '#ea580c', textDecoration: 'underline' },
  { tag: tags.url, color: '#c2410c' },
  { tag: tags.monospace, color: '#c2410c', fontFamily: "'JetBrains Mono', monospace" },
  { tag: tags.quote, color: '#475569', fontStyle: 'italic' },
  { tag: tags.keyword, color: '#c2410c' },
  { tag: tags.string, color: '#15803d' },
  { tag: tags.comment, color: '#64748b', fontStyle: 'italic' },
  { tag: tags.number, color: '#1d4ed8' },
]);

const PALETTE: Record<
  InkTheme,
  { bg: string; panel: string; hover: string; border: string; text: string; muted: string; accent: string; selection: string }
> = {
  paper: { bg: '#ffffff', panel: '#f8fafc', hover: '#f1f5f9', border: '#e2e8f0', text: '#1e293b', muted: '#94a3b8', accent: '#ea580c', selection: 'rgba(234, 88, 12, 0.18)' },
  midnight: { bg: '#121212', panel: '#1a1a1a', hover: '#262626', border: '#333333', text: '#d4d4d4', muted: '#525252', accent: '#f97316', selection: 'rgba(249, 115, 22, 0.25)' },
  nordic: { bg: '#0f172a', panel: '#1e293b', hover: '#334155', border: '#334155', text: '#e2e8f0', muted: '#64748b', accent: '#38bdf8', selection: 'rgba(56, 189, 248, 0.22)' },
  obsidian: { bg: '#000000', panel: '#0a0a0d', hover: '#171520', border: '#272235', text: '#f1eff7', muted: '#716b87', accent: '#a855f7', selection: 'rgba(168, 85, 247, 0.24)' },
  forest: { bg: '#0b1914', panel: '#10241d', hover: '#173329', border: '#1f4235', text: '#e2f2eb', muted: '#658d7e', accent: '#10b981', selection: 'rgba(16, 185, 129, 0.22)' },
  tokyo: { bg: '#16161e', panel: '#1d1e29', hover: '#292b3b', border: '#2f3347', text: '#e2e5f4', muted: '#677094', accent: '#f43f5e', selection: 'rgba(244, 63, 94, 0.24)' },
};

function buildThemeExtension(theme: InkTheme, fontSize: number) {
  const dark = isDarkTheme(theme);
  const p = PALETTE[theme];
  return [
    EditorView.theme(
      {
        '&': {
          height: '100%',
          fontSize: `${fontSize}px`,
          backgroundColor: p.bg,
          color: p.text,
        },
        '.cm-scroller': {
          overflow: 'auto',
          fontFamily: "'JetBrains Mono', ui-monospace, SFMono-Regular, Menlo, monospace",
          lineHeight: '1.7',
        },
        '.cm-content': {
          padding: '24px 16px 64px',
          caretColor: p.accent,
        },
        '.cm-cursor, .cm-dropCursor': {
          borderLeftColor: p.accent,
          borderLeftWidth: '2px',
        },
        '&.cm-focused .cm-selectionBackground, .cm-selectionBackground, .cm-content ::selection': {
          backgroundColor: p.selection,
        },
        '.cm-activeLine': {
          backgroundColor: dark ? 'rgba(255, 255, 255, 0.03)' : 'rgba(15, 23, 42, 0.03)',
        },
        '.cm-gutters': {
          backgroundColor: p.bg,
          borderRight: `1px solid ${p.border}`,
          color: p.muted,
          userSelect: 'none',
        },
        '.cm-activeLineGutter': {
          backgroundColor: p.panel,
          color: p.accent,
        },
        '.cm-panels': {
          backgroundColor: p.panel,
          color: p.text,
          borderTop: `1px solid ${p.border}`,
        },
        '.cm-tooltip-autocomplete': {
          backgroundColor: p.panel,
          border: `1px solid ${p.border}`,
          color: p.text,
        },
        '.cm-tooltip-autocomplete ul li[aria-selected]': {
          backgroundColor: p.hover,
          color: p.accent,
        },
      },
      { dark }
    ),
    syntaxHighlighting(dark ? darkHighlight : lightHighlight),
  ];
}

export const CodeMirrorEditor = forwardRef<CodeMirrorEditorHandle, CodeMirrorEditorProps>(
  ({ value, theme, fontSize = 14, showLineNumbers = true, onChange, onCursorChange, onScrollRatioChange }, ref) => {
    const containerRef = useRef<HTMLDivElement>(null);
    const viewRef = useRef<EditorView | null>(null);
    const themeCompartmentRef = useRef(new Compartment());
    const gutterCompartmentRef = useRef(new Compartment());
    const onChangeRef = useRef(onChange);
    const onCursorRef = useRef(onCursorChange);
    const onScrollRef = useRef(onScrollRatioChange);
    const suppressScrollEventRef = useRef(false);

    onChangeRef.current = onChange;
    onCursorRef.current = onCursorChange;
    onScrollRef.current = onScrollRatioChange;

    const wrapSelection = (view: EditorView, prefix: string, suffix: string, placeholder: string) => {
      const { from, to } = view.state.selection.main;
      const selected = view.state.sliceDoc(from, to);
      const text = selected || placeholder;
      const insert = `${prefix}${text}${suffix}`;
      view.dispatch({
        changes: { from, to, insert },
        selection: {
          anchor: from + prefix.length,
          head: from + prefix.length + text.length,
        },
      });
      return true;
    };

    useEffect(() => {
      if (!containerRef.current) return;

      const markdownKeymap = keymap.of([
        { key: 'Mod-b', run: (v) => wrapSelection(v, '**', '**', 'bold') },
        { key: 'Mod-i', run: (v) => wrapSelection(v, '*', '*', 'italic') },
        { key: 'Mod-`', run: (v) => wrapSelection(v, '`', '`', 'code') },
        indentWithTab,
      ]);

      const state = EditorState.create({
        doc: value,
        extensions: [
          gutterCompartmentRef.current.of(
            showLineNumbers ? [lineNumbers(), highlightActiveLineGutter(), foldGutter()] : []
          ),
          highlightActiveLine(),
          codeFolding(),
          history(),
          closeBrackets(),
          autocompletion({ override: [slashCommandCompletion] }),
          search({ top: true }),
          markdownKeymap,
          keymap.of([
            ...closeBracketsKeymap,
            ...defaultKeymap,
            ...searchKeymap,
            ...historyKeymap,
            ...foldKeymap,
          ]),
          markdown(),
          themeCompartmentRef.current.of(buildThemeExtension(theme, fontSize)),
          EditorView.lineWrapping,
          EditorView.updateListener.of((update) => {
            if (update.docChanged) {
              onChangeRef.current(update.state.doc.toString());
            }
            if (update.selectionSet || update.docChanged) {
              const head = update.state.selection.main.head;
              const lineObj = update.state.doc.lineAt(head);
              onCursorRef.current?.({
                line: lineObj.number,
                col: head - lineObj.from + 1,
              });
            }
          }),
        ],
      });

      const view = new EditorView({
        state,
        parent: containerRef.current,
      });

      const handleScroll = () => {
        if (suppressScrollEventRef.current) return;
        const scroller = view.scrollDOM;
        const max = scroller.scrollHeight - scroller.clientHeight;
        if (max > 0) {
          onScrollRef.current?.(scroller.scrollTop / max);
        }
      };

      view.scrollDOM.addEventListener('scroll', handleScroll, { passive: true });
      viewRef.current = view;
      view.focus();

      return () => {
        view.scrollDOM.removeEventListener('scroll', handleScroll);
        view.destroy();
        viewRef.current = null;
      };
    }, []);

    useEffect(() => {
      viewRef.current?.dispatch({
        effects: themeCompartmentRef.current.reconfigure(buildThemeExtension(theme, fontSize)),
      });
    }, [theme, fontSize]);

    useEffect(() => {
      viewRef.current?.dispatch({
        effects: gutterCompartmentRef.current.reconfigure(
          showLineNumbers ? [lineNumbers(), highlightActiveLineGutter(), foldGutter()] : []
        ),
      });
    }, [showLineNumbers]);

    useEffect(() => {
      const view = viewRef.current;
      if (!view) return;
      const current = view.state.doc.toString();
      if (current !== value) {
        view.dispatch({
          changes: { from: 0, to: current.length, insert: value },
        });
      }
    }, [value]);

    useImperativeHandle(ref, () => ({
      insertSyntax: (prefix: string, suffix = '', placeholder = '') => {
        const view = viewRef.current;
        if (!view) return;
        wrapSelection(view, prefix, suffix, placeholder);
        view.focus();
      },
      undo: () => {
        if (viewRef.current) {
          undo(viewRef.current);
          viewRef.current.focus();
        }
      },
      redo: () => {
        if (viewRef.current) {
          redo(viewRef.current);
          viewRef.current.focus();
        }
      },
      focus: () => {
        viewRef.current?.focus();
      },
      scrollToLine: (lineNumber: number) => {
        const view = viewRef.current;
        if (!view) return;
        const clamped = Math.max(1, Math.min(lineNumber, view.state.doc.lines));
        const line = view.state.doc.line(clamped);
        view.dispatch({
          selection: { anchor: line.from },
          effects: EditorView.scrollIntoView(line.from, { y: 'start', yMargin: 24 }),
        });
        view.focus();
      },
      setScrollRatio: (ratio: number) => {
        const view = viewRef.current;
        if (!view) return;
        const scroller = view.scrollDOM;
        const max = scroller.scrollHeight - scroller.clientHeight;
        if (max <= 0) return;
        suppressScrollEventRef.current = true;
        scroller.scrollTop = ratio * max;
        window.setTimeout(() => {
          suppressScrollEventRef.current = false;
        }, 80);
      },
    }));

    return <div ref={containerRef} className="h-full w-full overflow-hidden" />;
  }
);

CodeMirrorEditor.displayName = 'CodeMirrorEditor';
