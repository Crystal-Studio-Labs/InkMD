import { describe, it, expect } from 'vitest';
import {
  parseFrontmatter,
  extractHeadings,
  toggleNthTask,
  detectCalloutType,
} from '../src/features/preview/markdownExtensions';

describe('markdownExtensions', () => {
  it('parses YAML frontmatter and preserves body', () => {
    const md = `---\ntitle: InkMD Spec\ntags:\n  - markdown\n  - sync\n---\n# Hello\nWorld`;
    const result = parseFrontmatter(md);
    expect(result.metadata).toEqual({ title: 'InkMD Spec', tags: ['markdown', 'sync'] });
    expect(result.body).toBe('# Hello\nWorld');
    expect(result.raw).toContain('title: InkMD Spec');
  });

  it('extracts headings while ignoring fenced code blocks and deduplicating slugs', () => {
    const md = [
      '# Intro',
      '```bash',
      '# Not a heading',
      '```',
      '## Setup',
      '## Setup',
    ].join('\n');

    const headings = extractHeadings(md);
    expect(headings).toEqual([
      { level: 1, text: 'Intro', slug: 'intro', line: 1 },
      { level: 2, text: 'Setup', slug: 'setup', line: 5 },
      { level: 2, text: 'Setup', slug: 'setup-1', line: 6 },
    ]);
  });

  it('toggles only the target task checkbox outside code blocks', () => {
    const md = [
      '```md',
      '- [ ] Ignore inside code',
      '```',
      '- [ ] First task',
      '- [x] Second task',
    ].join('\n');

    const toggled = toggleNthTask(md, 1);
    expect(toggled).toContain('- [ ] First task');
    expect(toggled).toContain('- [ ] Second task');
  });

  it('detects Obsidian-style callouts', () => {
    expect(detectCalloutType('[!WARNING] Watch out')).toEqual({
      kind: 'warning',
      title: 'Watch out',
    });
    expect(detectCalloutType('[!note]')).toEqual({
      kind: 'note',
      title: 'NOTE',
    });
    expect(detectCalloutType('Normal blockquote')).toBeNull();
  });
});
