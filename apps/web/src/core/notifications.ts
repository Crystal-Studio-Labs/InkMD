export type NotificationCategory = 'driveSync' | 'appUpdates' | 'general';
export type NotificationLevel = 'info' | 'success' | 'warning' | 'error';

export interface NotificationPrefs {
  driveSync: boolean;
  appUpdates: boolean;
  osAlerts: boolean;
}

export interface ToastItem {
  id: string;
  level: NotificationLevel;
  title: string;
  message?: string;
  category: NotificationCategory;
  createdAt: number;
}

const PREFS_STORAGE_KEY = 'inkmd_notification_prefs_v1';

const DEFAULT_PREFS: NotificationPrefs = {
  driveSync: true,
  appUpdates: true,
  osAlerts: false,
};

const listeners = new Set<() => void>();
let toasts: ToastItem[] = [];
const timers = new Map<string, number>();

function emit() {
  for (const listener of listeners) {
    listener();
  }
}

export function getNotificationPrefs(): NotificationPrefs {
  if (typeof localStorage === 'undefined') return { ...DEFAULT_PREFS };
  try {
    const raw = localStorage.getItem(PREFS_STORAGE_KEY);
    if (!raw) return { ...DEFAULT_PREFS };
    const parsed = JSON.parse(raw) as Partial<NotificationPrefs>;
    return {
      driveSync: typeof parsed.driveSync === 'boolean' ? parsed.driveSync : DEFAULT_PREFS.driveSync,
      appUpdates: typeof parsed.appUpdates === 'boolean' ? parsed.appUpdates : DEFAULT_PREFS.appUpdates,
      osAlerts: typeof parsed.osAlerts === 'boolean' ? parsed.osAlerts : DEFAULT_PREFS.osAlerts,
    };
  } catch {
    return { ...DEFAULT_PREFS };
  }
}

export function saveNotificationPrefs(prefs: NotificationPrefs): void {
  if (typeof localStorage === 'undefined') return;
  localStorage.setItem(PREFS_STORAGE_KEY, JSON.stringify(prefs));
}

export function subscribeNotifications(listener: () => void): () => void {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}

export function getToasts(): ToastItem[] {
  return toasts;
}

export function dismissNotification(id: string): void {
  const timer = timers.get(id);
  if (timer !== undefined) {
    if (typeof window !== 'undefined') window.clearTimeout(timer);
    timers.delete(id);
  }
  const next = toasts.filter((t) => t.id !== id);
  if (next.length !== toasts.length) {
    toasts = next;
    emit();
  }
}

export function clearAllNotifications(): void {
  for (const timer of timers.values()) {
    if (typeof window !== 'undefined') window.clearTimeout(timer);
  }
  timers.clear();
  if (toasts.length > 0) {
    toasts = [];
    emit();
  }
}

export async function requestOsNotificationPermission(): Promise<NotificationPermission | 'unsupported'> {
  if (typeof window === 'undefined' || typeof Notification === 'undefined') {
    return 'unsupported';
  }
  if (Notification.permission === 'granted' || Notification.permission === 'denied') {
    return Notification.permission;
  }
  try {
    return await Notification.requestPermission();
  } catch {
    return 'denied';
  }
}

export function pushNotification(opts: {
  level?: NotificationLevel;
  title: string;
  message?: string;
  category?: NotificationCategory;
  durationMs?: number;
  prefs?: NotificationPrefs;
}): string | null {
  const category = opts.category ?? 'general';
  const prefs = opts.prefs ?? getNotificationPrefs();

  if (category === 'driveSync' && !prefs.driveSync) return null;
  if (category === 'appUpdates' && !prefs.appUpdates) return null;

  const id = `toast-${Date.now()}-${Math.random().toString(36).slice(2, 7)}`;
  const level = opts.level ?? 'info';
  const item: ToastItem = {
    id,
    level,
    title: opts.title,
    message: opts.message,
    category,
    createdAt: Date.now(),
  };

  // Cap visible toasts at 4 so screen stays uncluttered
  toasts = [...toasts.slice(-3), item];
  emit();

  if (typeof window !== 'undefined') {
    const duration = opts.durationMs ?? (level === 'error' ? 6000 : 3800);
    const timer = window.setTimeout(() => dismissNotification(id), duration);
    timers.set(id, timer);
  }

  // Fire native OS Notification API when tab is hidden and user opted in
  if (
    prefs.osAlerts &&
    typeof document !== 'undefined' &&
    document.hidden &&
    typeof Notification !== 'undefined' &&
    Notification.permission === 'granted'
  ) {
    try {
      new Notification(`InkMD — ${opts.title}`, {
        body: opts.message,
        icon: '/icon-512.png',
        tag: `inkmd-${category}`,
      });
    } catch {
      // Ignore environments that block Notification constructor
    }
  }

  return id;
}
