import { describe, it, expect } from 'vitest';
import { renderToStaticMarkup } from 'react-dom/server';
import { MarkdownPreview } from '../src/features/preview/MarkdownPreview';
import { extractHeadings, slugifyHeading, toggleNthTask } from '../src/features/preview/markdownExtensions';

function renderPreview(md: string): string {
  return renderToStaticMarkup(
    <MarkdownPreview
      markdown={md}
      previewRef={{ current: null }}
      onScroll={() => {}}
      onUpdateMarkdown={() => {}}
    />
  );
}

describe('Markdown renderer parity & extensions', () => {
  it('preserves inline formatting (bold, italic, code, links, math, mark) in Obsidian callout first paragraphs', () => {
    const md = [
      '> [!NOTE] Custom Title',
      '> Read **bold**, *italic*, `code`, ==mark==, [docs](https://example.com), and $E=mc^2$ carefully.',
      '',
      '> [!TIP]',
      '> Use `Ctrl+K` for **quick** actions.',
      '',
      '> [!IMPORTANT] Heads up',
      '> Line with H~2~O and x^2^.',
      '',
      '> [!WARNING] Care',
      '> Double check backups.',
      '',
      '> [!CAUTION] Danger',
      '> Irreversible step.',
    ].join('\n');

    const html = renderPreview(md);
    expect(html).toContain('data-callout="note"');
    expect(html).toContain('data-callout="tip"');
    expect(html).toContain('data-callout="important"');
    expect(html).toContain('data-callout="warning"');
    expect(html).toContain('data-callout="caution"');
    expect(html).toContain('<strong>bold</strong>');
    expect(html).toContain('<em>italic</em>');
    expect(html).toContain('<code>code</code>');
    expect(html).toContain('<mark>mark</mark>');
    expect(html).toContain('href="https://example.com"');
    expect(html).toContain('katex');
    expect(html).toContain('<sub>2</sub>');
    expect(html).toContain('<sup>2</sup>');
    expect(html).not.toContain('[!NOTE]');
    expect(html).not.toContain('[!TIP]');
  });

  it('supports ==highlight==, [[wikilinks]], and definition lists', () => {
    const md = [
      'Check ==highlighted idea== and open [[Architecture Notes|Arch Docs]].',
      '',
      'Markdown',
      ': Lightweight markup language',
      ': Great for local-first notes',
    ].join('\n');

    const html = renderPreview(md);
    expect(html).toContain('<mark>highlighted idea</mark>');
    expect(html).toContain('class="wikilink"');
    expect(html).toContain('data-wikilink="Architecture Notes"');
    expect(html).toContain('Arch Docs');
    expect(html).toContain('<dl>');
    expect(html).toContain('<dt>Markdown</dt>');
    expect(html).toContain('<dd>Lightweight markup language</dd>');
    expect(html).toContain('<dd>Great for local-first notes</dd>');
  });

  it('allows safe raw HTML tags and strips dangerous XSS payloads', () => {
    const md = [
      '<details open><summary>More</summary>Press <kbd>Ctrl</kbd>+<kbd>S</kbd>, <u>underlined</u>, <mark>hi</mark>, <center>centered</center><br/>line2</details>',
      '',
      '<script>alert(1)</script>',
      '',
      '<img src="https://example.com/a.png" alt="ok" onerror="alert(2)" />',
      '',
      '[bad](javascript:alert(3))',
      '',
      '<a href="javascript:alert(4)">raw bad</a>',
    ].join('\n');

    const html = renderPreview(md);
    expect(html).toContain('<details');
    expect(html).toContain('<summary>More</summary>');
    expect(html).toContain('<kbd>Ctrl</kbd>');
    expect(html).toContain('<u>underlined</u>');
    expect(html).toContain('<mark>hi</mark>');
    expect(html).toContain('<center>centered</center>');
    expect(html).toContain('<br/>');
    expect(html).not.toContain('<script');
    expect(html).not.toContain('onerror');
    expect(html).not.toContain('href="javascript:');
    expect(html).toContain('<span>bad</span>');
    expect(html).toContain('raw bad');
  });

  it('matches Unicode/CJK heading slugs with github-slugger and strips frontmatter before Outline extraction', () => {
    const md = [
      '---',
      '# yaml comment must NOT be a heading',
      'title: Unicode Test',
      '---',
      '# ଓଡ଼ିଆ ନୋଟ୍',
      '## 日本語見出し',
      '## Café Résumé',
      '## Café Résumé',
    ].join('\n');

    const headings = extractHeadings(md);
    expect(headings).toHaveLength(4);
    expect(headings[0]?.slug).toBe(slugifyHeading('ଓଡ଼ିଆ ନୋଟ୍'));
    expect(headings[1]?.slug).toBe(slugifyHeading('日本語見出し'));
    expect(headings[2]?.slug).toBe('café-résumé');
    expect(headings[3]?.slug).toBe('café-résumé-1');
    expect(headings[0]?.line).toBe(5);

    const html = renderPreview(md);
    expect(html).toContain(`id="${headings[1]?.slug}"`);
    expect(html).toContain(`id="${headings[2]?.slug}"`);
    expect(html).toContain(`id="${headings[3]?.slug}"`);
  });

  it('toggles tasks inside blockquotes and respects exact fence char and length', () => {
    const md = [
      '````md',
      '```',
      '- [ ] still inside 4-backtick fence',
      '```',
      '~~~',
      '- [ ] still inside backtick fence',
      '````',
      '- [ ] Outer task 0',
      '> - [ ] Quoted task 1',
      '> > - [x] Nested quoted task 2',
    ].join('\n');

    const t1 = toggleNthTask(md, 1);
    expect(t1).toContain('- [ ] Outer task 0');
    expect(t1).toContain('> - [x] Quoted task 1');
    expect(t1).toContain('> > - [x] Nested quoted task 2');

    const t2 = toggleNthTask(md, 2);
    expect(t2).toContain('> > - [ ] Nested quoted task 2');
    expect(t2).toContain('- [ ] still inside 4-backtick fence');
  });

  it('assigns deterministic data-task-index attributes without ref mutation', () => {
    const md = '- [ ] A\n- [x] B\n> - [ ] C';
    const html = renderPreview(md);
    expect(html).toContain('data-task-index="0"');
    expect(html).toContain('data-task-index="1"');
    expect(html).toContain('data-task-index="2"');
  });
});
