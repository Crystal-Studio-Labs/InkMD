export type InkTheme = 'dark' | 'light';

const THEME_STORAGE_KEY = 'inkmd_theme';

export function getInitialTheme(): InkTheme {
  const saved = localStorage.getItem(THEME_STORAGE_KEY);
  return saved === 'light' ? 'light' : 'dark';
}

export function applyTheme(theme: InkTheme): void {
  document.documentElement.setAttribute('data-theme', theme);
  localStorage.setItem(THEME_STORAGE_KEY, theme);
}
