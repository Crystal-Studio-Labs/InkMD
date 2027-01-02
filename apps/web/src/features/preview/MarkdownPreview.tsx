import React, { useMemo, useRef } from 'react';
import ReactMarkdown from 'react-markdown';
import remarkGfm from 'remark-gfm';
import remarkMath from 'remark-math';
import remarkFrontmatter from 'remark-frontmatter';
import remarkGemoji from 'remark-gemoji';
import rehypeRaw from 'rehype-raw';
import rehypeSanitize, { defaultSchema } from 'rehype-sanitize';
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
  remarkHighlight,
  remarkWikilinks,
  remarkDefinitionLists,
  rehypeTaskIndices,
} from './markdownExtensions';

const SANITIZE_SCHEMA = {
  ...defaultSchema,
  tagNames: Array.from(
    new Set([
      ...(defaultSchema.tagNames ?? []),
      'details',
      'summary',
      'kbd',
      'mark',
      'br',
      'sub',
      'sup',
      'u',
      'center',
      'table',
      'thead',
      'tbody',
      'tr',
      'th',
      'td',
      'img',
      'a',
      'p',
      'span',
      'div',
      'code',
      'pre',
      'dl',
      'dt',
      'dd',
      'section',
      'input',
    ])
  ),
  attributes: {
    ...defaultSchema.attributes,
    '*': [
      ...(defaultSchema.attributes?.['*'] ?? []),
      'className',
      'id',
      'title',
      'align',
      'ariaLabel',
      'ariaDescribedBy',
    ],
    a: ['href', 'title', 'target', 'rel', 'className', 'dataWikilink', 'dataFootnoteRef', 'dataFootnoteBackref'],
    code: [['className', /^language-/, 'math-inline', 'math-display']],
    div: [['className', 'math-display', /^language-/]],
    span: [['className', 'math-inline', 'math-display']],
    input: ['type', 'checked', 'disabled', 'dataTaskIndex'],
    details: ['open'],
    img: ['src', 'alt', 'title', 'width', 'height'],
    th: ['align', 'colSpan', 'rowSpan'],
    td: ['align', 'colSpan', 'rowSpan'],
    section: ['className', 'dataFootnotes'],
  },
  protocols: {
    ...defaultSchema.protocols,
    href: ['http', 'https', 'mailto'],
    src: ['http', 'https'],
  },
};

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

const CALLOUT_MARKER_RE = /^\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\][^\n]*\r?\n?/i;

/**
 * Strips the leading Obsidian callout marker (`[!NOTE]...`) from a React node
 * tree while preserving all subsequent inline elements (bold, italic, links,
 * code, math, sub/sup, mark).
 */
function stripCalloutMarkerFromNodes(nodes: React.ReactNode): {
  nodes: React.ReactNode[];
  stripped: boolean;
} {
  const arr = React.Children.toArray(nodes);
  const out: React.ReactNode[] = [];
  let stripped = false;

  for (let i = 0; i < arr.length; i++) {
    const child = arr[i];
    if (stripped) {
      out.push(child);
      continue;
    }
    if (typeof child === 'string') {
      if (!child.trim()) {
        continue;
      }
      const match = CALLOUT_MARKER_RE.exec(child);
      if (match) {
        stripped = true;
        const remainder = child.slice(match[0].length);
        // Also drop a single leading newline or whitespace-only fragment after the marker
        const cleaned = remainder.replace(/^\s*\r?\n/, '');
        if (cleaned) {
          out.push(cleaned);
        }
        continue;
      }
    }
    // If marker matched with a <br> right after it, drop the leading <br>
    out.push(child);
  }

  // Trim a single leading <br /> immediately left behind after stripping the marker
  if (stripped && out.length > 0 && React.isValidElement(out[0]) && out[0].type === 'br') {
    out.shift();
  }

  return { nodes: out, stripped };
}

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
  remarkHighlight,
  remarkWikilinks,
  remarkDefinitionLists,
];

const REHYPE_PLUGINS: any[] = [
  rehypeRaw,
  [rehypeSanitize, SANITIZE_SCHEMA],
  rehypeSlug,
  [rehypeAutolinkHeadings, { behavior: 'wrap' }],
  rehypeHighlight,
  rehypeKatex,
  rehypeTaskIndices,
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
  const firstLine = rawText.split('\n')[0] ?? '';
  const callout = detectCalloutType(firstLine);
  if (callout) {
    const childArray = React.Children.toArray(children);
    let handledFirstParagraph = false;
    const updatedChildren = childArray.map((node, index) => {
      if (
        !handledFirstParagraph &&
        React.isValidElement<{ children?: React.ReactNode }>(node) &&
        node.type === 'p'
      ) {
        const innerText = extractTextFromChildren(node.props.children).trimStart();
        if (/^\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]/i.test(innerText)) {
          handledFirstParagraph = true;
          const { nodes: remainingNodes } = stripCalloutMarkerFromNodes(node.props.children);
          return remainingNodes.length > 0 ? <p key={index}>{remainingNodes}</p> : null;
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
  lineHeight?: number;
  onScroll: () => void;
  onUpdateMarkdown: (updated: string) => void;
  onOpenWikilink?: (target: string) => void;
}

export const MarkdownPreview: React.FC<MarkdownPreviewProps> = React.memo(
  ({ markdown, previewRef, lineHeight, onScroll, onUpdateMarkdown, onOpenWikilink }) => {
    const { metadata: frontmatter, body: previewBody, raw: rawFrontmatter } = useMemo(
      () => parseFrontmatter(markdown),
      [markdown]
    );

    const latestRef = useRef({ previewBody, rawFrontmatter, onUpdateMarkdown, onOpenWikilink });
    latestRef.current = { previewBody, rawFrontmatter, onUpdateMarkdown, onOpenWikilink };

    const components = useMemo(
      () => ({
        a: ({
          href,
          children,
          node: _node,
          ...props
        }: React.AnchorHTMLAttributes<HTMLAnchorElement> & {
          node?: unknown;
          'data-wikilink'?: string;
        }) => {
          const wikiTarget =
            props['data-wikilink'] ??
            (href?.startsWith('#wikilink:') ? decodeURIComponent(href.slice('#wikilink:'.length)) : undefined);
          if (wikiTarget) {
            return (
              <a
                {...props}
                href={`#wikilink:${encodeURIComponent(wikiTarget)}`}
                className="wikilink"
                onClick={(e) => {
                  e.preventDefault();
                  latestRef.current.onOpenWikilink?.(wikiTarget);
                }}
              >
                {children}
              </a>
            );
          }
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
        },
        pre: PreRenderer,
        blockquote: BlockquoteRenderer,
        table: TableRenderer,
        input: ({
          type,
          checked,
          node: _node,
          ...props
        }: React.InputHTMLAttributes<HTMLInputElement> & {
          node?: unknown;
          'data-task-index'?: string;
        }) => {
          if (type === 'checkbox') {
            const rawIdx = props['data-task-index'];
            const currentIndex = rawIdx !== undefined ? Number(rawIdx) : -1;
            return (
              <input
                {...props}
                type="checkbox"
                checked={Boolean(checked)}
                disabled={false}
                onChange={() => {
                  if (currentIndex < 0 || Number.isNaN(currentIndex)) return;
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

    const style = lineHeight
      ? ({ '--preview-line-height': String(lineHeight) } as React.CSSProperties)
      : undefined;

    return (
      <div
        ref={previewRef}
        onScroll={onScroll}
        style={style}
        className="flex-1 overflow-y-auto p-6 md:p-10 markdown-preview"
      >
        <div className="markdown-preview-inner">
          {frontmatter && (
            <div className="frontmatter-card mb-6 rounded-md border border-[var(--border-color)] bg-[var(--bg-body)] p-3 text-xs font-mono">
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
      </div>
    );
  }
);

MarkdownPreview.displayName = 'MarkdownPreview';
