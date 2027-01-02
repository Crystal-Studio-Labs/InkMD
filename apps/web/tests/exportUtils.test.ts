// @vitest-environment jsdom
import { describe, it, expect, beforeEach } from 'vitest';
import {
  KATEX_VERSION,
  buildExportHtmlDocument,
  escapeHtml,
  sanitizeExportFilename,
} from '../src/features/export/exportUtils';

describe('exportUtils', () => {
  beforeEach(() => {
    document.documentElement.removeAttribute('data-theme');
    document.documentElement.removeAttribute('data-color-mode');
  });

  it('uses KaTeX 0.16.47 matching installed package version', () => {
    expect(KATEX_VERSION).toBe('0.16.47');
    const html = buildExportHtmlDocument('Spec', '<p>Hello</p>');
    expect(html).toContain('katex@0.16.47/dist/katex.min.css');
    expect(html).not.toContain('0.16.11');
  });

  it('escapes HTML titles and sanitizes dangerous export filenames', () => {
    expect(escapeHtml(`A & B <"C"> 'D'`)).toBe('A &amp; B &lt;&quot;C&quot;&gt; &#39;D&#39;');
    expect(sanitizeExportFilename('../dir/bad:name?.md')).toBe('__dir_bad_name_');
    expect(sanitizeExportFilename('   ')).toBe('inkmd');
  });

  it('embeds active theme styling, callouts, frontmatter, and matching highlight.js tokens', () => {
    document.documentElement.setAttribute('data-color-mode', 'dark');
    const darkHtml = buildExportHtmlDocument('Dark Note', '<div class="callout callout-tip">Tip</div>');
    expect(darkHtml).toContain('.callout-tip');
    expect(darkHtml).toContain('.frontmatter-card');
    expect(darkHtml).toContain('#c678dd'); // dark keyword token

    document.documentElement.setAttribute('data-color-mode', 'light');
    const lightHtml = buildExportHtmlDocument('Light Note', '<mark>hi</mark>');
    expect(lightHtml).toContain('#a626a4'); // light keyword token
    expect(lightHtml).toContain('max-width: 760px');
  });
});
