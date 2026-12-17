// @vitest-environment jsdom
import { describe, it, expect, beforeEach } from 'vitest';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import {
  DEFAULT_THEME,
  INK_THEMES,
  THEME_STORAGE_KEY,
  applyTheme,
  getInitialTheme,
  isDarkTheme,
  resolveTheme,
  type InkTheme,
} from '../src/core/theme';

describe('InkMD themes', () => {
  beforeEach(() => {
    localStorage.clear();
    document.documentElement.removeAttribute('data-theme');
  });

  it('defaults to Paper Light as the sole light theme alongside 5 dark themes', () => {
    expect(DEFAULT_THEME).toBe('paper');
    expect(INK_THEMES).toHaveLength(6);

    const lightThemes = INK_THEMES.filter((t) => !t.isDark);
    const darkThemes = INK_THEMES.filter((t) => t.isDark);
    expect(lightThemes).toHaveLength(1);
    expect(darkThemes).toHaveLength(5);

    expect(INK_THEMES[0]).toMatchObject({
      id: 'paper',
      label: 'Paper Light',
      isDark: false,
      swatchBg: '#ffffff',
      swatchAccent: '#ea580c',
    });

    expect(INK_THEMES.map((t) => t.id)).toEqual([
      'paper',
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
    expect(isDarkTheme('paper')).toBe(false);
    expect(isDarkTheme('midnight')).toBe(true);
    expect(isDarkTheme('nordic')).toBe(true);
    expect(isDarkTheme('obsidian')).toBe(true);
    expect(isDarkTheme('forest')).toBe(true);
    expect(isDarkTheme('tokyo')).toBe(true);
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

  it('persists and applies valid themes cleanly', () => {
    applyTheme('obsidian');
    expect(document.documentElement.getAttribute('data-theme')).toBe('obsidian');
    expect(localStorage.getItem(THEME_STORAGE_KEY)).toBe('obsidian');
    expect(getInitialTheme()).toBe('obsidian');

    applyTheme('forest');
    expect(getInitialTheme()).toBe('forest');

    applyTheme('tokyo');
    expect(getInitialTheme()).toBe('tokyo');
  });

  it('defines CSS variables for all 6 themes and removes sepia from index.css', () => {
    const css = readFileSync(resolve(__dirname, '../src/index.css'), 'utf8');
    expect(css).not.toContain('data-theme="sepia"');
    for (const theme of INK_THEMES) {
      expect(css).toContain(`html[data-theme="${theme.id}"]`);
    }
    expect(css).toContain('--accent: #a855f7');
    expect(css).toContain('--accent: #10b981');
    expect(css).toContain('--accent: #f43f5e');
  });
});
