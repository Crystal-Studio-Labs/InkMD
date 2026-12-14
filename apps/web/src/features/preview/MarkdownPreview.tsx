import React, { useMemo, useRef } from 'react';
import ReactMarkdown from 'react-markdown';
import remarkGfm from 'remark-gfm';
import remarkMath from 'remark-math';
import remarkFrontmatter from 'remark-frontmatter';
import remarkGemoji from 'remark-gemoji';
import rehypeHighlight from 'rehype-highlight';
import rehypeKatex from 'rehype-katex';
import rehypeSlug from 'rehype-slug';
import rehypeAutolinkHeadings from 'rehype-autolink-headings';
import { Tag } from 'lucide-react';
import { MermaidBlock } from './MermaidBlock';
import { CodeBlock } from './CodeBlock';
import { CalloutBlock } from './CalloutBlock';
import {
  parseFrontmatter,
  toggleNthTask,
  detectCalloutType,
  remarkSubSup,
} from './markdownExtensions';

function extractTextFromChildren(node: React.ReactNode): string {
  if (typeof node === 'string' || typeof node === 'number') return String(node);
  if (Array.isArray(node)) return node.map(extractTextFromChildren).join('');
  if (React.isValidElement<{ children?: React.ReactNode }>(node)) {
    return extractTextFromChildren(node.props.children);
  }
  return '';
}

export function isSafeHref(href?: string): boolean {
  if (!href) return false;
  const trimmed = href.trim();
  if (trimmed.startsWith('#') || trimmed.startsWith('/')) return true;
  try {
    const parsed = new URL(trimmed);
    return ['http:', 'https:', 'mailto:'].includes(parsed.protocol);
  } catch {
    return false;
  }
}

const LinkRenderer: React.FC<
  React.AnchorHTMLAttributes<HTMLAnchorElement> & { node?: unknown }
> = ({ href, children, node: _node, ...props }) => {
  if (!isSafeHref(href)) {
    return <span>{children}</span>;
  }
  const isExternal = href?.startsWith('http://') || href?.startsWith('https://');
  return (
    <a
      {...props}
      href={href}
      target={isExternal ? '_blank' : undefined}
      rel={isExternal ? 'noopener noreferrer' : undefined}
    >
      {children}
    </a>
  );
};

const TableRenderer: React.FC<
  React.TableHTMLAttributes<HTMLTableElement> & { node?: unknown }
> = ({ children, node: _node, ...props }) => (
  <div className="overflow-x-auto my-5">
    <table {...props}>{children}</table>
  </div>
);

const REMARK_PLUGINS: any[] = [
  [remarkGfm, { singleTilde: false }],
  remarkMath,
  remarkFrontmatter,
  remarkGemoji,
  remarkSubSup,
];
const REHYPE_PLUGINS: any[] = [
  rehypeSlug,
  [rehypeAutolinkHeadings, { behavior: 'wrap' }],
  rehypeHighlight,
  rehypeKatex,
];

const PreRenderer: React.FC<React.HTMLAttributes<HTMLPreElement>> = ({ children }) => {
  const child = React.Children.toArray(children)[0];
  if (React.isValidElement<{ className?: string; children?: React.ReactNode }>(child)) {
    const className = child.props.className || '';
    const match = /language-([\w-]+)/.exec(className);
    const lang = match?.[1];
    const rawCode = extractTextFromChildren(child.props.children).replace(/\n$/, '');
    if (lang === 'mermaid') {
      return <MermaidBlock chart={rawCode} />;
    }
    return (
      <CodeBlock language={lang} rawCode={rawCode}>
        {children}
      </CodeBlock>
    );
  }
  return <pre>{children}</pre>;
};

const BlockquoteRenderer: React.FC<React.BlockquoteHTMLAttributes<HTMLQuoteElement>> = ({ children }) => {
  const rawText = extractTextFromChildren(children).trimStart();
  const firstLine = rawText.split('\n')[0] || '';
  const callout = detectCalloutType(firstLine);
  if (callout) {
    const childArray = React.Children.toArray(children);
    const updatedChildren = childArray.map((node, index) => {
      if (React.isValidElement<{ children?: React.ReactNode }>(node)) {
        const innerText = extractTextFromChildren(node.props.children).trimStart();
        if (/^\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]/i.test(innerText)) {
          const remainder = innerText.replace(
            /^\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\][^\n]*\n?/i,
            ''
          );
          return remainder ? <p key={index}>{remainder}</p> : null;
        }
      }
      return node;
    });
    return (
      <CalloutBlock kind={callout.kind} title={callout.title}>
        {updatedChildren}
      </CalloutBlock>
    );
  }
  return <blockquote>{children}</blockquote>;
};

interface MarkdownPreviewProps {
  markdown: string;
  previewRef: React.RefObject<HTMLDivElement | null>;
  onScroll: () => void;
  onUpdateMarkdown: (updated: string) => void;
}

export const MarkdownPreview: React.FC<MarkdownPreviewProps> = React.memo(
  ({ markdown, previewRef, onScroll, onUpdateMarkdown }) => {
    const { metadata: frontmatter, body: previewBody, raw: rawFrontmatter } = useMemo(
      () => parseFrontmatter(markdown),
      [markdown]
    );

    const taskIndexRef = useRef(0);
    taskIndexRef.current = 0;

    const latestRef = useRef({ previewBody, rawFrontmatter, onUpdateMarkdown });
    latestRef.current = { previewBody, rawFrontmatter, onUpdateMarkdown };

    const components = useMemo(
      () => ({
        a: LinkRenderer,
        pre: PreRenderer,
        blockquote: BlockquoteRenderer,
        table: TableRenderer,
        input: ({
          type,
          checked,
          node: _node,
          ...props
        }: React.InputHTMLAttributes<HTMLInputElement> & { node?: unknown }) => {
          if (type === 'checkbox') {
            const currentIndex = taskIndexRef.current++;
            return (
              <input
                {...props}
                type="checkbox"
                checked={Boolean(checked)}
                disabled={false}
                onChange={() => {
                  const { previewBody: body, rawFrontmatter: raw, onUpdateMarkdown: update } =
                    latestRef.current;
                  update(`${raw ?? ''}${toggleNthTask(body, currentIndex)}`);
                }}
              />
            );
          }
          return <input type={type} checked={checked} {...props} />;
        },
      }),
      []
    );

    return (
      <div
        ref={previewRef}
        onScroll={onScroll}
        className="flex-1 overflow-y-auto p-6 md:p-10 markdown-preview"
      >
        {frontmatter && (
          <div className="mb-6 rounded-md border border-[var(--border-color)] bg-[var(--bg-body)] p-3 text-xs font-mono">
            <div className="flex items-center gap-1.5 text-[var(--accent)] uppercase tracking-wider text-[10px] mb-2">
              <Tag size={12} /> Frontmatter
            </div>
            <div className="flex flex-wrap gap-2">
              {Object.entries(frontmatter).map(([k, v]) => (
                <span
                  key={k}
                  className="px-2 py-0.5 rounded bg-[var(--bg-panel)] border border-[var(--border-color)] text-[var(--text-primary)]"
                >
                  <span className="text-[var(--text-muted)]">{k}:</span>{' '}
                  {Array.isArray(v) ? v.join(', ') : String(v)}
                </span>
              ))}
            </div>
          </div>
        )}

        <ReactMarkdown
          remarkPlugins={REMARK_PLUGINS}
          rehypePlugins={REHYPE_PLUGINS}
          components={components}
        >
          {previewBody}
        </ReactMarkdown>
        <div className="h-12" />
      </div>
    );
  }
);

MarkdownPreview.displayName = 'MarkdownPreview';
