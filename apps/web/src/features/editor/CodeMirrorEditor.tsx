import { useEffect, useImperativeHandle, useRef, forwardRef } from 'react';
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
  evictDocState: (docId: string) => void;
}

interface CodeMirrorEditorProps {
  docId: string;
  value: string;
  theme: InkTheme;
  fontSize?: number;
  lineHeight?: number;
  showLineNumbers?: boolean;
  onChange: (value: string) => void;
  onCursorChange?: (pos: CursorPosition) => void;
  onScrollRatioChange?: (ratio: number) => void;
}

const darkHighlight = HighlightStyle.define([
  { tag: tags.heading, color: '#ffffff', fontWeight: '700' },
  { tag: tags.strong, color: '#f5f5f5', fontWeight: '700' },
  { tag: tags.emphasis, color: '#e5e5e5', fontStyle: 'italic' },
  { tag: tags.strikethrough, textDecoration: 'line-through', color: '#949494' },
  { tag: tags.link, color: '#fb923c', textDecoration: 'underline' },
  { tag: tags.url, color: '#fdba74' },
  { tag: tags.monospace, color: '#fb923c', fontFamily: "'JetBrains Mono', monospace" },
  { tag: tags.quote, color: '#b3b3b3', fontStyle: 'italic' },
  { tag: tags.keyword, color: '#c678dd' },
  { tag: tags.string, color: '#98c379' },
  { tag: tags.comment, color: '#8b949e', fontStyle: 'italic' },
  { tag: tags.number, color: '#d19a66' },
]);

const lightHighlight = HighlightStyle.define([
  { tag: tags.heading, color: '#0f172a', fontWeight: '700' },
  { tag: tags.strong, color: '#0f172a', fontWeight: '700' },
  { tag: tags.emphasis, color: '#334155', fontStyle: 'italic' },
  { tag: tags.strikethrough, textDecoration: 'line-through', color: '#526071' },
  { tag: tags.link, color: '#c2410c', textDecoration: 'underline' },
  { tag: tags.url, color: '#9a3412' },
  { tag: tags.monospace, color: '#9a3412', fontFamily: "'JetBrains Mono', monospace" },
  { tag: tags.quote, color: '#475569', fontStyle: 'italic' },
  { tag: tags.keyword, color: '#a626a4' },
  { tag: tags.string, color: '#2b7a30' },
  { tag: tags.comment, color: '#5c6370', fontStyle: 'italic' },
  { tag: tags.number, color: '#986801' },
]);

const PALETTE: Record<
  InkTheme,
  { bg: string; panel: string; hover: string; border: string; text: string; muted: string; accent: string; selection: string }
> = {
  paper: { bg: '#ffffff', panel: '#f8fafc', hover: '#f1f5f9', border: '#cbd5e1', text: '#1e293b', muted: '#526071', accent: '#c2410c', selection: 'rgba(194, 65, 12, 0.14)' },
  cream: { bg: '#fbf6ec', panel: '#f3ecdd', hover: '#e9dfc9', border: '#d6c9ae', text: '#2c2418', muted: '#63543d', accent: '#9a3412', selection: 'rgba(154, 52, 18, 0.14)' },
  'solarized-light': { bg: '#fdf6e3', panel: '#f3ebd3', hover: '#e8dfc2', border: '#cfc5a8', text: '#2e3e44', muted: '#526368', accent: '#b4440e', selection: 'rgba(180, 68, 14, 0.14)' },
  'nord-light': { bg: '#eceff4', panel: '#e2e7ef', hover: '#d5dce7', border: '#c2cbd8', text: '#2e3440', muted: '#4c566a', accent: '#2b5f8f', selection: 'rgba(43, 95, 143, 0.16)' },
  midnight: { bg: '#121212', panel: '#1a1a1a', hover: '#262626', border: '#333333', text: '#e5e5e5', muted: '#949494', accent: '#f97316', selection: 'rgba(249, 115, 22, 0.25)' },
  nordic: { bg: '#0f172a', panel: '#162238', hover: '#23324d', border: '#334155', text: '#e2e8f0', muted: '#8b9cb5', accent: '#38bdf8', selection: 'rgba(56, 189, 248, 0.22)' },
  obsidian: { bg: '#000000', panel: '#0a0a0d', hover: '#171520', border: '#272235', text: '#f1eff7', muted: '#938ca8', accent: '#a855f7', selection: 'rgba(168, 85, 247, 0.24)' },
  forest: { bg: '#0b1914', panel: '#10241d', hover: '#173329', border: '#1f4235', text: '#e2f2eb', muted: '#84b0a0', accent: '#10b981', selection: 'rgba(16, 185, 129, 0.22)' },
  tokyo: { bg: '#16161e', panel: '#1d1e29', hover: '#292b3b', border: '#2f3347', text: '#e2e5f4', muted: '#8c95ba', accent: '#f43f5e', selection: 'rgba(244, 63, 94, 0.24)' },
};

function buildThemeExtension(theme: InkTheme, fontSize: number, lineHeight: number) {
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
          lineHeight: String(lineHeight),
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
          backgroundColor: dark ? 'rgba(255, 255, 255, 0.035)' : 'rgba(15, 23, 42, 0.035)',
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

function wrapSelection(view: EditorView, prefix: string, suffix: string, placeholder: string) {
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
}

export const CodeMirrorEditor = forwardRef<CodeMirrorEditorHandle, CodeMirrorEditorProps>(
  (
    {
      docId,
      value,
      theme,
      fontSize = 14,
      lineHeight = 1.75,
      showLineNumbers = true,
      onChange,
      onCursorChange,
      onScrollRatioChange,
    },
    ref
  ) => {
    const containerRef = useRef<HTMLDivElement>(null);
    const viewRef = useRef<EditorView | null>(null);
    const themeCompartmentRef = useRef(new Compartment());
    const gutterCompartmentRef = useRef(new Compartment());
    const stateCacheRef = useRef<Map<string, EditorState>>(new Map());
    const scrollCacheRef = useRef<Map<string, number>>(new Map());
    const activeDocIdRef = useRef<string>(docId);
    const onChangeRef = useRef(onChange);
    const onCursorRef = useRef(onCursorChange);
    const onScrollRef = useRef(onScrollRatioChange);
    const suppressScrollEventRef = useRef(false);
    const scrollTimerRef = useRef<number | null>(null);
    const isSwitchingDocRef = useRef(false);

    onChangeRef.current = onChange;
    onCursorRef.current = onCursorChange;
    onScrollRef.current = onScrollRatioChange;

    const createEditorState = (docText: string, t: InkTheme, fs: number, lh: number, ln: boolean) => {
      const markdownKeymap = keymap.of([
        { key: 'Mod-b', run: (v) => wrapSelection(v, '**', '**', 'bold') },
        { key: 'Mod-i', run: (v) => wrapSelection(v, '*', '*', 'italic') },
        { key: 'Mod-`', run: (v) => wrapSelection(v, '`', '`', 'code') },
        indentWithTab,
      ]);

      return EditorState.create({
        doc: docText,
        extensions: [
          gutterCompartmentRef.current.of(
            ln ? [lineNumbers(), highlightActiveLineGutter(), foldGutter()] : []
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
          themeCompartmentRef.current.of(buildThemeExtension(t, fs, lh)),
          EditorView.lineWrapping,
          EditorView.updateListener.of((update) => {
            if (isSwitchingDocRef.current) return;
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
    };

    useEffect(() => {
      if (!containerRef.current) return;

      const initialState =
        stateCacheRef.current.get(docId) ??
        createEditorState(value, theme, fontSize, lineHeight, showLineNumbers);

      const view = new EditorView({
        state: initialState,
        parent: containerRef.current,
      });

      const handleScroll = () => {
        if (suppressScrollEventRef.current) return;
        const scroller = view.scrollDOM;
        scrollCacheRef.current.set(activeDocIdRef.current, scroller.scrollTop);
        const max = scroller.scrollHeight - scroller.clientHeight;
        if (max > 0) {
          onScrollRef.current?.(scroller.scrollTop / max);
        }
      };

      view.scrollDOM.addEventListener('scroll', handleScroll, { passive: true });
      viewRef.current = view;
      activeDocIdRef.current = docId;
      view.focus();

      return () => {
        if (scrollTimerRef.current !== null) {
          window.clearTimeout(scrollTimerRef.current);
          scrollTimerRef.current = null;
        }
        stateCacheRef.current.set(activeDocIdRef.current, view.state);
        scrollCacheRef.current.set(activeDocIdRef.current, view.scrollDOM.scrollTop);
        view.scrollDOM.removeEventListener('scroll', handleScroll);
        view.destroy();
        viewRef.current = null;
      };
    }, []);

    // Switch per-tab EditorState seamlessly preserving undo/redo, cursor, selection & scroll
    useEffect(() => {
      const view = viewRef.current;
      if (!view) return;
      if (activeDocIdRef.current === docId) return;

      // Save outgoing tab state & scroll position
      stateCacheRef.current.set(activeDocIdRef.current, view.state);
      scrollCacheRef.current.set(activeDocIdRef.current, view.scrollDOM.scrollTop);

      activeDocIdRef.current = docId;
      const cached = stateCacheRef.current.get(docId);
      const nextState =
        cached ?? createEditorState(value, theme, fontSize, lineHeight, showLineNumbers);

      isSwitchingDocRef.current = true;
      view.setState(nextState);
      // Ensure active theme/font/gutter match current settings even if tab was cached earlier
      view.dispatch({
        effects: [
          themeCompartmentRef.current.reconfigure(buildThemeExtension(theme, fontSize, lineHeight)),
          gutterCompartmentRef.current.reconfigure(
            showLineNumbers ? [lineNumbers(), highlightActiveLineGutter(), foldGutter()] : []
          ),
        ],
      });
      // Sync external changes (e.g. from Drive pull while tab was inactive)
      if (nextState.doc.toString() !== value) {
        view.dispatch({
          changes: { from: 0, to: nextState.doc.length, insert: value },
        });
      }
      isSwitchingDocRef.current = false;

      // Report restored cursor position
      const head = view.state.selection.main.head;
      const lineObj = view.state.doc.lineAt(head);
      onCursorRef.current?.({
        line: lineObj.number,
        col: head - lineObj.from + 1,
      });

      // Restore tab scroll position on next frame
      const savedScroll = scrollCacheRef.current.get(docId) ?? 0;
      suppressScrollEventRef.current = true;
      view.scrollDOM.scrollTop = savedScroll;
      if (scrollTimerRef.current !== null) {
        window.clearTimeout(scrollTimerRef.current);
      }
      scrollTimerRef.current = window.setTimeout(() => {
        suppressScrollEventRef.current = false;
        scrollTimerRef.current = null;
      }, 80);
    }, [docId]);

    useEffect(() => {
      viewRef.current?.dispatch({
        effects: themeCompartmentRef.current.reconfigure(
          buildThemeExtension(theme, fontSize, lineHeight)
        ),
      });
    }, [theme, fontSize, lineHeight]);

    useEffect(() => {
      viewRef.current?.dispatch({
        effects: gutterCompartmentRef.current.reconfigure(
          showLineNumbers ? [lineNumbers(), highlightActiveLineGutter(), foldGutter()] : []
        ),
      });
    }, [showLineNumbers]);

    // Sync external value updates (e.g. task toggle in preview or Drive sync pull) for active tab
    useEffect(() => {
      const view = viewRef.current;
      if (!view || activeDocIdRef.current !== docId) return;
      const current = view.state.doc.toString();
      if (current !== value) {
        const { anchor, head } = view.state.selection.main;
        const clampedAnchor = Math.min(anchor, value.length);
        const clampedHead = Math.min(head, value.length);
        isSwitchingDocRef.current = true;
        view.dispatch({
          changes: { from: 0, to: current.length, insert: value },
          selection: { anchor: clampedAnchor, head: clampedHead },
        });
        isSwitchingDocRef.current = false;
      }
    }, [value, docId]);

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
        if (scrollTimerRef.current !== null) {
          window.clearTimeout(scrollTimerRef.current);
        }
        scrollTimerRef.current = window.setTimeout(() => {
          suppressScrollEventRef.current = false;
          scrollTimerRef.current = null;
        }, 80);
      },
      evictDocState: (id: string) => {
        stateCacheRef.current.delete(id);
        scrollCacheRef.current.delete(id);
      },
    }));

    return <div ref={containerRef} className="h-full w-full overflow-hidden" />;
  }
);

CodeMirrorEditor.displayName = 'CodeMirrorEditor';
