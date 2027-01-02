export type InkTheme =
  | 'paper'
  | 'cream'
  | 'solarized-light'
  | 'nord-light'
  | 'midnight'
  | 'nordic'
  | 'obsidian'
  | 'forest'
  | 'tokyo';

export interface ThemeMeta {
  id: InkTheme;
  label: string;
  description: string;
  isDark: boolean;
  swatchBg: string;
  swatchAccent: string;
}

export const DEFAULT_THEME: InkTheme = 'paper';
export const DEFAULT_DARK_THEME: InkTheme = 'midnight';
export const THEME_STORAGE_KEY = 'inkmd_theme_v2';
export const FOLLOW_SYSTEM_STORAGE_KEY = 'inkmd_theme_follow_system';
export const LAST_LIGHT_THEME_KEY = 'inkmd_last_light_theme';
export const LAST_DARK_THEME_KEY = 'inkmd_last_dark_theme';

export const INK_THEMES: ThemeMeta[] = [
  // Light Themes (4)
  {
    id: 'paper',
    label: 'Paper Light',
    description: 'Crisp white studio workspace',
    isDark: false,
    swatchBg: '#ffffff',
    swatchAccent: '#c2410c',
  },
  {
    id: 'cream',
    label: 'Warm Cream',
    description: 'Soft sunlit parchment tones',
    isDark: false,
    swatchBg: '#fbf6ec',
    swatchAccent: '#9a3412',
  },
  {
    id: 'solarized-light',
    label: 'Solarized Light',
    description: 'Classic precision warm ivory',
    isDark: false,
    swatchBg: '#fdf6e3',
    swatchAccent: '#b4440e',
  },
  {
    id: 'nord-light',
    label: 'Nord Light',
    description: 'Frosty polar daylight palette',
    isDark: false,
    swatchBg: '#eceff4',
    swatchAccent: '#2b5f8f',
  },
  // Dark Themes (5)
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

export const LIGHT_THEMES = INK_THEMES.filter((t) => !t.isDark);
export const DARK_THEMES = INK_THEMES.filter((t) => t.isDark);

const DARK_THEME_SET = new Set<InkTheme>(DARK_THEMES.map((t) => t.id));

/** Resolve any stored or legacy theme key (e.g. 'sepia') to a valid InkTheme. */
export function resolveTheme(raw: string | null | undefined): InkTheme {
  if (raw && INK_THEMES.some((t) => t.id === raw)) {
    return raw as InkTheme;
  }
  return DEFAULT_THEME;
}

export function getSystemPrefersDark(): boolean {
  if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') {
    return false;
  }
  return window.matchMedia('(prefers-color-scheme: dark)').matches;
}

export function getFollowSystem(): boolean {
  if (typeof localStorage === 'undefined') return false;
  return localStorage.getItem(FOLLOW_SYSTEM_STORAGE_KEY) === 'true';
}

export function setFollowSystem(enabled: boolean): void {
  if (typeof localStorage === 'undefined') return;
  localStorage.setItem(FOLLOW_SYSTEM_STORAGE_KEY, String(enabled));
}

export function getLastThemeForPolarity(isDark: boolean): InkTheme {
  if (typeof localStorage === 'undefined') {
    return isDark ? DEFAULT_DARK_THEME : DEFAULT_THEME;
  }
  const key = isDark ? LAST_DARK_THEME_KEY : LAST_LIGHT_THEME_KEY;
  const saved = localStorage.getItem(key);
  if (saved && INK_THEMES.some((t) => t.id === saved && t.isDark === isDark)) {
    return saved as InkTheme;
  }
  return isDark ? DEFAULT_DARK_THEME : DEFAULT_THEME;
}

export function resolveEffectiveTheme(
  preferred: InkTheme,
  followSystem: boolean,
  systemIsDark: boolean
): InkTheme {
  const valid = resolveTheme(preferred);
  if (!followSystem) return valid;
  if (isDarkTheme(valid) === systemIsDark) return valid;
  return getLastThemeForPolarity(systemIsDark);
}

export function getInitialTheme(): InkTheme {
  if (typeof localStorage === 'undefined') return DEFAULT_THEME;
  const saved = localStorage.getItem(THEME_STORAGE_KEY);
  const resolved = resolveTheme(saved);
  if (saved && saved !== resolved) {
    localStorage.setItem(THEME_STORAGE_KEY, resolved);
  }
  return resolveEffectiveTheme(resolved, getFollowSystem(), getSystemPrefersDark());
}

export function applyTheme(theme: InkTheme): void {
  const resolved = resolveTheme(theme);
  const dark = isDarkTheme(resolved);
  if (typeof document !== 'undefined') {
    document.documentElement.setAttribute('data-theme', resolved);
    document.documentElement.setAttribute('data-color-mode', dark ? 'dark' : 'light');
  }
  if (typeof localStorage !== 'undefined') {
    localStorage.setItem(THEME_STORAGE_KEY, resolved);
    localStorage.setItem(dark ? LAST_DARK_THEME_KEY : LAST_LIGHT_THEME_KEY, resolved);
  }
}

export function isDarkTheme(theme: InkTheme): boolean {
  return DARK_THEME_SET.has(theme);
}
