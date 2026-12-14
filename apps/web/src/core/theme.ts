export type InkTheme = 'paper' | 'midnight' | 'nordic' | 'sepia';

export interface ThemeMeta {
  id: InkTheme;
  label: string;
  isDark: boolean;
  swatchBg: string;
  swatchAccent: string;
}

export const INK_THEMES: ThemeMeta[] = [
  { id: 'paper', label: 'Paper Light', isDark: false, swatchBg: '#ffffff', swatchAccent: '#ea580c' },
  { id: 'midnight', label: 'Midnight Dark', isDark: true, swatchBg: '#121212', swatchAccent: '#f97316' },
  { id: 'nordic', label: 'Nordic Slate', isDark: true, swatchBg: '#0f172a', swatchAccent: '#38bdf8' },
  { id: 'sepia', label: 'Sepia Warm', isDark: false, swatchBg: '#fbf7f0', swatchAccent: '#b45309' },
];

const THEME_STORAGE_KEY = 'inkmd_theme_v2';

export function getInitialTheme(): InkTheme {
  const saved = localStorage.getItem(THEME_STORAGE_KEY) as InkTheme | null;
  if (saved && INK_THEMES.some((t) => t.id === saved)) return saved;
  return 'paper';
}

export function applyTheme(theme: InkTheme): void {
  document.documentElement.setAttribute('data-theme', theme);
  localStorage.setItem(THEME_STORAGE_KEY, theme);
}

export function isDarkTheme(theme: InkTheme): boolean {
  return theme === 'midnight' || theme === 'nordic';
}
