import { parse as parseYaml } from 'yaml';
import GithubSlugger from 'github-slugger';

export interface FrontmatterResult {
  metadata: Record<string, unknown> | null;
  body: string;
  raw: string | null;
}

export interface HeadingItem {
  level: number;
  text: string;
  slug: string;
  line: number;
}

export type CalloutKind = 'note' | 'tip' | 'important' | 'warning' | 'caution';

export function parseFrontmatter(markdown: string): FrontmatterResult {
  const match = markdown.match(/^---\r?\n([\s\S]*?)\r?\n---\r?\n?/);
  if (!match) {
    return { metadata: null, body: markdown, raw: null };
  }

  try {
    const parsed = parseYaml(match[1] ?? '');
    if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
      return {
        metadata: parsed as Record<string, unknown>,
        body: markdown.slice(match[0].length),
        raw: match[0],
      };
    }
  } catch {
    // Malformed YAML frontmatter: leave document untouched
  }

  return { metadata: null, body: markdown, raw: null };
}

/** Unicode/CJK-safe GitHub-style slug matching rehype-slug verbatim. */
export function slugifyHeading(text: string): string {
  const slugger = new GithubSlugger();
  return slugger.slug(text);
}

export function extractHeadings(markdown: string): HeadingItem[] {
  const { body, raw } = parseFrontmatter(markdown);
  const lineOffset = raw ? raw.split(/\r?\n/).length - (raw.endsWith('\n') ? 1 : 0) : 0;
  const lines = body.split(/\r?\n/);
  const headings: HeadingItem[] = [];
  const slugger = new GithubSlugger();
  let inCodeBlock = false;
  let fenceChar = '';
  let fenceLen = 0;

  lines.forEach((line, idx) => {
    const trimmed = line.trim();
    const fenceMatch = trimmed.match(/^(`{3,}|~{3,})/);
    if (fenceMatch && fenceMatch[1]) {
      const marker = fenceMatch[1];
      if (!inCodeBlock) {
        inCodeBlock = true;
        fenceChar = marker[0] ?? '`';
        fenceLen = marker.length;
      } else if (marker[0] === fenceChar && marker.length >= fenceLen && trimmed === marker) {
        inCodeBlock = false;
        fenceChar = '';
        fenceLen = 0;
      }
      return;
    }

    if (inCodeBlock) return;

    const match = line.match(/^(#{1,6})\s+(.+?)\s*#*$/);
    if (match && match[1] && match[2]) {
      const cleanText = match[2].replace(/[*_`~[\]]/g, '').trim();
      const slug = slugger.slug(cleanText) || 'section';

      headings.push({
        level: match[1].length,
        text: cleanText,
        slug,
        line: idx + 1 + lineOffset,
      });
    }
  });

  return headings;
}

/**
 * Toggles the Nth task checkbox outside fenced code blocks, matching exact
 * fence character & length and supporting checkboxes inside blockquotes.
 */
export function toggleNthTask(markdown: string, targetTaskIndex: number): string {
  const lines = markdown.split(/\r?\n/);
  let currentTask = 0;
  let inCodeBlock = false;
  let fenceChar = '';
  let fenceLen = 0;

  for (let i = 0; i < lines.length; i++) {
    const line = lines[i] ?? '';
    const strippedQuote = line.replace(/^(?:\s*>\s*)+/, '');
    const trimmed = strippedQuote.trim();
    const fenceMatch = trimmed.match(/^(`{3,}|~{3,})/);

    if (fenceMatch && fenceMatch[1]) {
      const marker = fenceMatch[1];
      if (!inCodeBlock) {
        inCodeBlock = true;
        fenceChar = marker[0] ?? '`';
        fenceLen = marker.length;
        continue;
      } else if (marker[0] === fenceChar && marker.length >= fenceLen && trimmed === marker) {
        inCodeBlock = false;
        fenceChar = '';
        fenceLen = 0;
        continue;
      }
    }

    if (inCodeBlock) continue;

    const taskMatch = line.match(/^((?:\s*>\s*)*\s*(?:[-*+]|\d+\.)\s+\[)([ xX])(\](?:\s+.*|$))$/);
    if (taskMatch && taskMatch[1] !== undefined && taskMatch[2] !== undefined && taskMatch[3] !== undefined) {
      if (currentTask === targetTaskIndex) {
        const nextMark = taskMatch[2] === ' ' ? 'x' : ' ';
        lines[i] = `${taskMatch[1]}${nextMark}${taskMatch[3]}`;
        break;
      }
      currentTask++;
    }
  }

  return lines.join('\n');
}

export function detectCalloutType(firstLine: string): { kind: CalloutKind; title: string } | null {
  const match = firstLine.trim().match(/^\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]\s*(.*)$/i);
  if (!match || !match[1]) return null;
  const kind = match[1].toLowerCase() as CalloutKind;
  const title = (match[2] ?? '').trim() || match[1].toUpperCase();
  return { kind, title };
}

export interface MdastNode {
  type: string;
  value?: string;
  data?: Record<string, unknown>;
  children?: MdastNode[];
}

export interface HastNode {
  type: string;
  tagName?: string;
  properties?: Record<string, unknown>;
  children?: HastNode[];
}

const SKIP_INLINE_TYPES = new Set(['code', 'inlineCode', 'math', 'inlineMath', 'html']);
const SUBSUP_PATTERN = /\^([^\s^]+?)\^|(?<!~)~([^\s~]+?)~(?!~)/g;

function transformSubSupChildren(nodes: MdastNode[]): MdastNode[] {
  const out: MdastNode[] = [];
  for (const node of nodes) {
    if (SKIP_INLINE_TYPES.has(node.type) || node.type === 'link') {
      out.push(node);
      continue;
    }
    if (node.type === 'text' && typeof node.value === 'string') {
      const text = node.value;
      SUBSUP_PATTERN.lastIndex = 0;
      let lastIndex = 0;
      let match: RegExpExecArray | null;
      let matchedAny = false;
      while ((match = SUBSUP_PATTERN.exec(text)) !== null) {
        matchedAny = true;
        if (match.index > lastIndex) {
          out.push({ type: 'text', value: text.slice(lastIndex, match.index) });
        }
        const isSup = match[1] !== undefined;
        const inner = (isSup ? match[1] : match[2]) ?? '';
        out.push({
          type: isSup ? 'superscript' : 'subscript',
          data: { hName: isSup ? 'sup' : 'sub' },
          children: [{ type: 'text', value: inner }],
        });
        lastIndex = match.index + match[0].length;
      }
      if (!matchedAny) {
        out.push(node);
      } else if (lastIndex < text.length) {
        out.push({ type: 'text', value: text.slice(lastIndex) });
      }
      continue;
    }
    if (node.children) {
      out.push({ ...node, children: transformSubSupChildren(node.children) });
    } else {
      out.push(node);
    }
  }
  return out;
}

/** Remark plugin converting `x^2^` -> `<sup>2</sup>` and `H~2~O` -> `<sub>2</sub>`. */
export function remarkSubSup() {
  return (tree: MdastNode) => {
    if (tree.children) {
      tree.children = transformSubSupChildren(tree.children);
    }
  };
}

const HIGHLIGHT_PATTERN = /==([^=\n]+?)==/g;

function transformHighlightChildren(nodes: MdastNode[]): MdastNode[] {
  const out: MdastNode[] = [];
  for (const node of nodes) {
    if (SKIP_INLINE_TYPES.has(node.type)) {
      out.push(node);
      continue;
    }
    if (node.type === 'text' && typeof node.value === 'string') {
      const text = node.value;
      HIGHLIGHT_PATTERN.lastIndex = 0;
      let lastIndex = 0;
      let match: RegExpExecArray | null;
      let matchedAny = false;
      while ((match = HIGHLIGHT_PATTERN.exec(text)) !== null) {
        const inner = match[1];
        if (!inner) continue;
        matchedAny = true;
        if (match.index > lastIndex) {
          out.push({ type: 'text', value: text.slice(lastIndex, match.index) });
        }
        out.push({
          type: 'highlight',
          data: { hName: 'mark' },
          children: [{ type: 'text', value: inner }],
        });
        lastIndex = match.index + match[0].length;
      }
      if (!matchedAny) {
        out.push(node);
      } else if (lastIndex < text.length) {
        out.push({ type: 'text', value: text.slice(lastIndex) });
      }
      continue;
    }
    if (node.children) {
      out.push({ ...node, children: transformHighlightChildren(node.children) });
    } else {
      out.push(node);
    }
  }
  return out;
}

/** Remark plugin converting `==highlighted text==` -> `<mark>highlighted text</mark>`. */
export function remarkHighlight() {
  return (tree: MdastNode) => {
    if (tree.children) {
      tree.children = transformHighlightChildren(tree.children);
    }
  };
}

const WIKILINK_PATTERN = /\[\[([^[\]|#\n]+?)(?:#([^[\]|\n]+?))?(?:\|([^[\]\n]+?))?\]\]/g;

function transformWikilinkChildren(nodes: MdastNode[]): MdastNode[] {
  const out: MdastNode[] = [];
  for (const node of nodes) {
    if (SKIP_INLINE_TYPES.has(node.type) || node.type === 'link') {
      out.push(node);
      continue;
    }
    if (node.type === 'text' && typeof node.value === 'string') {
      const text = node.value;
      WIKILINK_PATTERN.lastIndex = 0;
      let lastIndex = 0;
      let match: RegExpExecArray | null;
      let matchedAny = false;
      while ((match = WIKILINK_PATTERN.exec(text)) !== null) {
        const target = match[1]?.trim();
        if (!target) continue;
        matchedAny = true;
        if (match.index > lastIndex) {
          out.push({ type: 'text', value: text.slice(lastIndex, match.index) });
        }
        const heading = match[2]?.trim();
        const alias = match[3]?.trim() || (heading ? `${target} › ${heading}` : target);
        const encoded = encodeURIComponent(target);
        out.push({
          type: 'wikilink',
          data: {
            hName: 'a',
            hProperties: {
              href: `#wikilink:${encoded}`,
              className: ['wikilink'],
              'data-wikilink': target,
            },
          },
          children: [{ type: 'text', value: alias }],
        });
        lastIndex = match.index + match[0].length;
      }
      if (!matchedAny) {
        out.push(node);
      } else if (lastIndex < text.length) {
        out.push({ type: 'text', value: text.slice(lastIndex) });
      }
      continue;
    }
    if (node.children) {
      out.push({ ...node, children: transformWikilinkChildren(node.children) });
    } else {
      out.push(node);
    }
  }
  return out;
}

/** Remark plugin converting `[[Note]]` / `[[Note|Label]]` into clickable wikilink anchors. */
export function remarkWikilinks() {
  return (tree: MdastNode) => {
    if (tree.children) {
      tree.children = transformWikilinkChildren(tree.children);
    }
  };
}

/**
 * Remark plugin converting definition list paragraphs (`Term\n: Definition`)
 * into semantic `<dl><dt>...</dt><dd>...</dd></dl>` elements.
 */
export function remarkDefinitionLists() {
  return (tree: MdastNode) => {
    if (!tree.children) return;
    const out: MdastNode[] = [];

    for (const node of tree.children) {
      if (node.type === 'paragraph' && node.children && node.children.length > 0) {
        const first = node.children[0];
        if (first && first.type === 'text' && typeof first.value === 'string' && first.value.includes('\n: ')) {
          const lines = first.value.split(/\r?\n/);
          const term = lines[0]?.trim();
          const defLines = lines.slice(1);
          if (term && defLines.length > 0 && defLines.every((l) => l.startsWith(': '))) {
            const dlChildren: MdastNode[] = [
              {
                type: 'definitionTerm',
                data: { hName: 'dt' },
                children: [{ type: 'text', value: term }],
              },
            ];
            for (const defLine of defLines) {
              dlChildren.push({
                type: 'definitionDescription',
                data: { hName: 'dd' },
                children: [{ type: 'text', value: defLine.slice(2).trim() }],
              });
            }
            out.push({
              type: 'definitionList',
              data: { hName: 'dl' },
              children: dlChildren,
            });
            continue;
          }
        }
      }
      out.push(node);
    }

    tree.children = out;
  };
}

/**
 * Pure rehype plugin assigning sequential `data-task-index` attributes to task
 * checkboxes so MarkdownPreview never mutates refs during React render.
 */
export function rehypeTaskIndices() {
  return (tree: HastNode) => {
    let idx = 0;
    const walk = (node: HastNode) => {
      if (
        node.type === 'element' &&
        node.tagName === 'input' &&
        node.properties?.type === 'checkbox'
      ) {
        node.properties['data-task-index'] = String(idx++);
        return;
      }
      if (node.children) {
        for (const child of node.children) {
          walk(child);
        }
      }
    };
    walk(tree);
  };
}
