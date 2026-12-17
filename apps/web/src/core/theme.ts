export type InkTheme = 'paper' | 'midnight' | 'nordic' | 'obsidian' | 'forest' | 'tokyo';

export interface ThemeMeta {
  id: InkTheme;
  label: string;
  description: string;
  isDark: boolean;
  swatchBg: string;
  swatchAccent: string;
}

export const DEFAULT_THEME: InkTheme = 'paper';
export const THEME_STORAGE_KEY = 'inkmd_theme_v2';

export const INK_THEMES: ThemeMeta[] = [
  {
    id: 'paper',
    label: 'Paper Light',
    description: 'Crisp white studio workspace',
    isDark: false,
    swatchBg: '#ffffff',
    swatchAccent: '#ea580c',
  },
  {
    id: 'midnight',
    label: 'Midnight Dark',
    description: 'High-contrast charcoal dark',
    isDark: true,
    swatchBg: '#121212',
    swatchAccent: '#f97316',
  },
  {
    id: 'nordic',
    label: 'Nordic Slate',
    description: 'Cool slate blue ink',
    isDark: true,
    swatchBg: '#0f172a',
    swatchAccent: '#38bdf8',
  },
  {
    id: 'obsidian',
    label: 'Obsidian AMOLED',
    description: 'Pure black OLED contrast',
    isDark: true,
    swatchBg: '#000000',
    swatchAccent: '#a855f7',
  },
  {
    id: 'forest',
    label: 'Forest Pine',
    description: 'Deep evergreen botanical dark',
    isDark: true,
    swatchBg: '#0b1914',
    swatchAccent: '#10b981',
  },
  {
    id: 'tokyo',
    label: 'Tokyo Dusk',
    description: 'Atmospheric twilight indigo',
    isDark: true,
    swatchBg: '#16161e',
    swatchAccent: '#f43f5e',
  },
];

const DARK_THEME_SET = new Set<InkTheme>(
  INK_THEMES.filter((t) => t.isDark).map((t) => t.id)
);

/** Resolve any stored or legacy theme key (e.g. 'sepia') to a valid InkTheme. */
export function resolveTheme(raw: string | null | undefined): InkTheme {
  if (raw && INK_THEMES.some((t) => t.id === raw)) {
    return raw as InkTheme;
  }
  return DEFAULT_THEME;
}

export function getInitialTheme(): InkTheme {
  if (typeof localStorage === 'undefined') return DEFAULT_THEME;
  const saved = localStorage.getItem(THEME_STORAGE_KEY);
  const resolved = resolveTheme(saved);
  if (saved && saved !== resolved) {
    // Gracefully migrate legacy stored keys such as 'sepia' to 'paper'.
    localStorage.setItem(THEME_STORAGE_KEY, resolved);
  }
  return resolved;
}

export function applyTheme(theme: InkTheme): void {
  const resolved = resolveTheme(theme);
  if (typeof document !== 'undefined') {
    document.documentElement.setAttribute('data-theme', resolved);
  }
  if (typeof localStorage !== 'undefined') {
    localStorage.setItem(THEME_STORAGE_KEY, resolved);
  }
}

export function isDarkTheme(theme: InkTheme): boolean {
  return DARK_THEME_SET.has(theme);
}
