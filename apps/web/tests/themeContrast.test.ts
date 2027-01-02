import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { INK_THEMES } from '../src/core/theme';

function parseHexRgb(hex: string): [number, number, number] {
  const clean = hex.replace('#', '');
  const full =
    clean.length === 3
      ? clean
          .split('')
          .map((c) => c + c)
          .join('')
      : clean;
  const num = parseInt(full, 16);
  return [(num >> 16) & 255, (num >> 8) & 255, num & 255];
}

function relativeLuminance(hex: string): number {
  const [r, g, b] = parseHexRgb(hex).map((channel) => {
    const s = channel / 255;
    return s <= 0.03928 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4);
  });
  return 0.2126 * (r ?? 0) + 0.7152 * (g ?? 0) + 0.0722 * (b ?? 0);
}

function contrastRatio(fg: string, bg: string): number {
  const l1 = relativeLuminance(fg);
  const l2 = relativeLuminance(bg);
  const lighter = Math.max(l1, l2);
  const darker = Math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

function extractThemeVars(css: string, themeId: string): Record<string, string> {
  const re = new RegExp(`html\\[data-theme="${themeId}"\\]\\s*\\{([^}]+)\\}`);
  const match = re.exec(css);
  if (!match || !match[1]) {
    throw new Error(`Missing CSS block for theme: ${themeId}`);
  }
  const vars: Record<string, string> = {};
  for (const line of match[1].split(';')) {
    const idx = line.indexOf(':');
    if (idx === -1) continue;
    const key = line.slice(0, idx).trim();
    const val = line.slice(idx + 1).trim();
    if (key.startsWith('--')) {
      vars[key] = val;
    }
  }
  return vars;
}

describe('Theme WCAG AA contrast ratios across all 9 themes', () => {
  const css = readFileSync(resolve(__dirname, '../src/index.css'), 'utf8');

  for (const theme of INK_THEMES) {
    it(`${theme.label} (${theme.id}) meets WCAG AA contrast`, () => {
      const vars = extractThemeVars(css, theme.id);
      const bg = vars['--bg-body'];
      const textPrimary = vars['--text-primary'];
      const textSecondary = vars['--text-secondary'];
      const textMuted = vars['--text-muted'];
      const heading = vars['--heading-color'];
      const accent = vars['--accent'];

      expect(bg && textPrimary && textSecondary && textMuted && heading && accent).toBeTruthy();

      expect(contrastRatio(heading!, bg!)).toBeGreaterThanOrEqual(4.5);
      expect(contrastRatio(textPrimary!, bg!)).toBeGreaterThanOrEqual(4.5);
      expect(contrastRatio(textSecondary!, bg!)).toBeGreaterThanOrEqual(4.5);
      expect(contrastRatio(textMuted!, bg!)).toBeGreaterThanOrEqual(4.5);
      expect(contrastRatio(accent!, bg!)).toBeGreaterThanOrEqual(3.0);
    });
  }
});
