import React, { useMemo } from 'react';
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
} from './markdownExtensions';

function extractTextFromChildren(node: React.ReactNode): string {
  if (typeof node === 'string' || typeof node === 'number') return String(node);
  if (Array.isArray(node)) return node.map(extractTextFromChildren).join('');
  if (React.isValidElement<{ children?: React.ReactNode }>(node)) {
    return extractTextFromChildren(node.props.children);
  }
  return '';
}

interface MarkdownPreviewProps {
  markdown: string;
  previewRef: React.RefObject<HTMLDivElement | null>;
  onScroll: () => void;
  onUpdateMarkdown: (updated: string) => void;
}

export const MarkdownPreview: React.FC<MarkdownPreviewProps> = ({
  markdown,
  previewRef,
  onScroll,
  onUpdateMarkdown,
}) => {
  const { metadata: frontmatter, body: previewBody, raw: rawFrontmatter } = useMemo(
    () => parseFrontmatter(markdown),
    [markdown]
  );

  let taskRenderIndex = 0;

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
        remarkPlugins={[remarkGfm, remarkMath, remarkFrontmatter, remarkGemoji]}
        rehypePlugins={[
          rehypeSlug,
          [rehypeAutolinkHeadings, { behavior: 'wrap' }],
          rehypeHighlight,
          rehypeKatex,
        ]}
        components={{
          pre({ children }) {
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
          },
          blockquote({ children }) {
            const rawText = extractTextFromChildren(children);
            const firstLine = rawText.split('\n')[0] || '';
            const callout = detectCalloutType(firstLine);
            if (callout) {
              const childArray = React.Children.toArray(children);
              const updatedChildren = childArray.map((node, index) => {
                if (index === 0 && React.isValidElement<{ children?: React.ReactNode }>(node)) {
                  const innerText = extractTextFromChildren(node.props.children);
                  const remainder = innerText.replace(
                    /^\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\][^\n]*\n?/i,
                    ''
                  );
                  return remainder ? <p key={index}>{remainder}</p> : null;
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
          },
          input({ type, checked, ...props }) {
            if (type === 'checkbox') {
              const currentIndex = taskRenderIndex++;
              return (
                <input
                  {...props}
                  type="checkbox"
                  checked={Boolean(checked)}
                  disabled={false}
                  onChange={() => {
                    const updatedBody = toggleNthTask(previewBody, currentIndex);
                    onUpdateMarkdown(`${rawFrontmatter ?? ''}${updatedBody}`);
                  }}
                />
              );
            }
            return <input type={type} checked={checked} {...props} />;
          },
        }}
      >
        {previewBody}
      </ReactMarkdown>
      <div className="h-12" />
    </div>
  );
};
