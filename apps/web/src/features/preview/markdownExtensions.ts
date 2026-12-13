import { parse as parseYaml } from 'yaml';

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
    const parsed = parseYaml(match[1]);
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

export function slugifyHeading(text: string): string {
  return text
    .toLowerCase()
    .trim()
    .replace(/[^\w\s-]/g, '')
    .replace(/\s+/g, '-');
}

export function extractHeadings(markdown: string): HeadingItem[] {
  const lines = markdown.split(/\r?\n/);
  const headings: HeadingItem[] = [];
  const slugCounts = new Map<string, number>();
  let inCodeBlock = false;
  let fenceChar = '';

  lines.forEach((line, idx) => {
    const trimmed = line.trim();
    const fenceMatch = trimmed.match(/^(`{3,}|~{3,})/);
    if (fenceMatch) {
      if (!inCodeBlock) {
        inCodeBlock = true;
        fenceChar = fenceMatch[1][0];
      } else if (trimmed.startsWith(fenceChar.repeat(3))) {
        inCodeBlock = false;
        fenceChar = '';
      }
      return;
    }

    if (inCodeBlock) return;

    const match = line.match(/^(#{1,6})\s+(.+?)\s*#*$/);
    if (match) {
      const cleanText = match[2].replace(/[*_`~[\]]/g, '').trim();
      const baseSlug = slugifyHeading(cleanText) || 'section';
      const count = slugCounts.get(baseSlug) ?? 0;
      slugCounts.set(baseSlug, count + 1);
      const slug = count === 0 ? baseSlug : `${baseSlug}-${count}`;

      headings.push({
        level: match[1].length,
        text: cleanText,
        slug,
        line: idx + 1,
      });
    }
  });

  return headings;
}

export function toggleNthTask(markdown: string, targetTaskIndex: number): string {
  const lines = markdown.split(/\r?\n/);
  let currentTask = 0;
  let inCodeBlock = false;

  for (let i = 0; i < lines.length; i++) {
    const trimmed = lines[i].trim();
    if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
      inCodeBlock = !inCodeBlock;
      continue;
    }
    if (inCodeBlock) continue;

    const taskMatch = lines[i].match(/^(\s*(?:[-*+]|\d+\.)\s+\[)([ xX])(\]\s+.*)$/);
    if (taskMatch) {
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
  if (!match) return null;
  const kind = match[1].toLowerCase() as CalloutKind;
  const title = match[2].trim() || match[1].toUpperCase();
  return { kind, title };
}
