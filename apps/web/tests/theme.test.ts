import { describe, it, expect } from 'vitest';
import { INK_THEMES, isDarkTheme } from '../src/core/theme';

describe('InkMD themes', () => {
  it('defaults to Paper Light and exposes four curated color themes', () => {
    expect(INK_THEMES).toHaveLength(4);
    expect(INK_THEMES[0].id).toBe('paper');
    expect(INK_THEMES[0].label).toBe('Paper Light');
    expect(INK_THEMES[0].isDark).toBe(false);
  });

  it('classifies light and dark themes accurately', () => {
    expect(isDarkTheme('paper')).toBe(false);
    expect(isDarkTheme('sepia')).toBe(false);
    expect(isDarkTheme('midnight')).toBe(true);
    expect(isDarkTheme('nordic')).toBe(true);
  });
});
