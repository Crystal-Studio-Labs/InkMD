import React, { useEffect, useImperativeHandle, useRef, forwardRef } from 'react';
import { EditorState } from '@codemirror/state';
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
import { closeBrackets, closeBracketsKeymap } from '@codemirror/autocomplete';
import { tags } from '@lezer/highlight';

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
  onChange: (value: string) => void;
  onCursorChange?: (pos: CursorPosition) => void;
  onScrollRatioChange?: (ratio: number) => void;
}

const inkMdHighlightStyle = HighlightStyle.define([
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

export const CodeMirrorEditor = forwardRef<CodeMirrorEditorHandle, CodeMirrorEditorProps>(
  ({ value, onChange, onCursorChange, onScrollRatioChange }, ref) => {
    const containerRef = useRef<HTMLDivElement>(null);
    const viewRef = useRef<EditorView | null>(null);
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

      const retroTheme = EditorView.theme(
        {
          '&': {
            height: '100%',
            fontSize: '14px',
            backgroundColor: '#121212',
            color: '#d4d4d4',
          },
          '.cm-scroller': {
            overflow: 'auto',
            fontFamily: "'JetBrains Mono', ui-monospace, SFMono-Regular, Menlo, monospace",
            lineHeight: '1.7',
          },
          '.cm-content': {
            padding: '24px 16px 64px',
            caretColor: '#f97316',
          },
          '.cm-cursor, .cm-dropCursor': {
            borderLeftColor: '#f97316',
            borderLeftWidth: '2px',
          },
          '&.cm-focused .cm-selectionBackground, .cm-selectionBackground, .cm-content ::selection': {
            backgroundColor: 'rgba(249, 115, 22, 0.25)',
          },
          '.cm-activeLine': {
            backgroundColor: 'rgba(255, 255, 255, 0.025)',
          },
          '.cm-gutters': {
            backgroundColor: '#121212',
            borderRight: '1px solid #262626',
            color: '#525252',
            userSelect: 'none',
          },
          '.cm-activeLineGutter': {
            backgroundColor: '#1a1a1a',
            color: '#f97316',
          },
          '.cm-panels': {
            backgroundColor: '#1a1a1a',
            color: '#e5e5e5',
            borderTop: '1px solid #333333',
          },
          '.cm-searchMatch': {
            backgroundColor: 'rgba(249, 115, 22, 0.25)',
            outline: '1px solid rgba(249, 115, 22, 0.6)',
          },
          '.cm-button': {
            backgroundImage: 'none',
            backgroundColor: '#262626',
            border: '1px solid #333333',
            color: '#e5e5e5',
            borderRadius: '4px',
          },
          '.cm-textfield': {
            backgroundColor: '#121212',
            border: '1px solid #333333',
            color: '#e5e5e5',
            borderRadius: '4px',
          },
        },
        { dark: true }
      );

      const markdownKeymap = keymap.of([
        { key: 'Mod-b', run: (v) => wrapSelection(v, '**', '**', 'bold') },
        { key: 'Mod-i', run: (v) => wrapSelection(v, '*', '*', 'italic') },
        { key: 'Mod-`', run: (v) => wrapSelection(v, '`', '`', 'code') },
        indentWithTab,
      ]);

      const state = EditorState.create({
        doc: value,
        extensions: [
          lineNumbers(),
          highlightActiveLineGutter(),
          highlightActiveLine(),
          foldGutter(),
          codeFolding(),
          history(),
          closeBrackets(),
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
          syntaxHighlighting(inkMdHighlightStyle),
          retroTheme,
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
        requestAnimationFrame(() => {
          suppressScrollEventRef.current = false;
        });
      },
    }));

    return <div ref={containerRef} className="h-full w-full overflow-hidden" />;
  }
);

CodeMirrorEditor.displayName = 'CodeMirrorEditor';
