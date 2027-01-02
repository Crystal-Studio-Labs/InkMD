// @vitest-environment jsdom
import { describe, it, expect, beforeEach } from 'vitest';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import {
  DARK_THEMES,
  DEFAULT_THEME,
  INK_THEMES,
  LIGHT_THEMES,
  THEME_STORAGE_KEY,
  applyTheme,
  getInitialTheme,
  isDarkTheme,
  resolveEffectiveTheme,
  resolveTheme,
  setFollowSystem,
  type InkTheme,
} from '../src/core/theme';

describe('InkMD themes (9 total: 4 Light + 5 Dark)', () => {
  beforeEach(() => {
    localStorage.clear();
    document.documentElement.removeAttribute('data-theme');
    document.documentElement.removeAttribute('data-color-mode');
  });

  it('defaults to Paper Light alongside 3 new light themes and 5 dark themes', () => {
    expect(DEFAULT_THEME).toBe('paper');
    expect(INK_THEMES).toHaveLength(9);
    expect(LIGHT_THEMES).toHaveLength(4);
    expect(DARK_THEMES).toHaveLength(5);

    expect(LIGHT_THEMES.map((t) => t.id)).toEqual([
      'paper',
      'cream',
      'solarized-light',
      'nord-light',
    ]);
    expect(DARK_THEMES.map((t) => t.id)).toEqual([
      'midnight',
      'nordic',
      'obsidian',
      'forest',
      'tokyo',
    ]);

    expect(INK_THEMES.some((t) => (t.id as string) === 'sepia')).toBe(false);
  });

  it('matches exact dark palette background and accent colors', () => {
    const byId = Object.fromEntries(INK_THEMES.map((t) => [t.id, t]));
    expect(byId.cream).toMatchObject({ label: 'Warm Cream', swatchBg: '#fbf6ec', isDark: false });
    expect(byId['solarized-light']).toMatchObject({
      label: 'Solarized Light',
      swatchBg: '#fdf6e3',
      isDark: false,
    });
    expect(byId['nord-light']).toMatchObject({
      label: 'Nord Light',
      swatchBg: '#eceff4',
      isDark: false,
    });
    expect(byId.midnight).toMatchObject({ swatchBg: '#121212', swatchAccent: '#f97316', isDark: true });
    expect(byId.nordic).toMatchObject({ swatchBg: '#0f172a', swatchAccent: '#38bdf8', isDark: true });
    expect(byId.obsidian).toMatchObject({
      label: 'Obsidian AMOLED',
      swatchBg: '#000000',
      swatchAccent: '#a855f7',
      isDark: true,
    });
    expect(byId.forest).toMatchObject({
      label: 'Forest Pine',
      swatchBg: '#0b1914',
      swatchAccent: '#10b981',
      isDark: true,
    });
    expect(byId.tokyo).toMatchObject({
      label: 'Tokyo Dusk',
      swatchBg: '#16161e',
      swatchAccent: '#f43f5e',
      isDark: true,
    });
  });

  it('classifies light and dark themes accurately', () => {
    for (const t of LIGHT_THEMES) expect(isDarkTheme(t.id)).toBe(false);
    for (const t of DARK_THEMES) expect(isDarkTheme(t.id)).toBe(true);
    expect(isDarkTheme('sepia' as InkTheme)).toBe(false);
  });

  it('migrates legacy stored sepia theme gracefully to paper', () => {
    expect(resolveTheme('sepia')).toBe('paper');
    expect(resolveTheme('unknown-theme')).toBe('paper');
    expect(resolveTheme(null)).toBe('paper');

    localStorage.setItem(THEME_STORAGE_KEY, 'sepia');
    expect(getInitialTheme()).toBe('paper');
    expect(localStorage.getItem(THEME_STORAGE_KEY)).toBe('paper');
  });

  it('persists and applies valid themes along with data-color-mode', () => {
    applyTheme('cream');
    expect(document.documentElement.getAttribute('data-theme')).toBe('cream');
    expect(document.documentElement.getAttribute('data-color-mode')).toBe('light');

    applyTheme('obsidian');
    expect(document.documentElement.getAttribute('data-theme')).toBe('obsidian');
    expect(document.documentElement.getAttribute('data-color-mode')).toBe('dark');
    expect(localStorage.getItem(THEME_STORAGE_KEY)).toBe('obsidian');
    expect(getInitialTheme()).toBe('obsidian');
  });

  it('supports Follow System polarity resolution remembering last light/dark choices', () => {
    applyTheme('nord-light');
    applyTheme('forest');
    setFollowSystem(true);

    expect(resolveEffectiveTheme('forest', true, false)).toBe('nord-light');
    expect(resolveEffectiveTheme('nord-light', true, true)).toBe('forest');
    expect(resolveEffectiveTheme('cream', false, true)).toBe('cream');
  });

  it('defines CSS variables for all 9 themes and removes sepia from index.css', () => {
    const css = readFileSync(resolve(__dirname, '../src/index.css'), 'utf8');
    expect(css).not.toContain('data-theme="sepia"');
    for (const theme of INK_THEMES) {
      expect(css).toContain(`html[data-theme="${theme.id}"]`);
    }
    expect(css).toContain('html[data-color-mode="light"]');
    expect(css).toContain('html[data-color-mode="dark"]');
    expect(css).toContain('max-width: 760px');
  });
});
