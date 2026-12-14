export const WEB_APP_VERSION = '1.0.0';
export const GITHUB_RELEASES_API =
  'https://api.github.com/repos/Crystal-Studio-Labs/InkMD/releases/latest';
export const GITHUB_RELEASES_URL =
  'https://github.com/Crystal-Studio-Labs/InkMD/releases';

const SESSION_CACHE_KEY = 'inkmd_github_release_cache_v1';
const CACHE_TTL_MS = 30 * 60 * 1000;

export interface WebReleaseAsset {
  name: string;
  downloadUrl: string;
  size: number;
}

export interface WebGitHubRelease {
  tagName: string;
  normalizedVersion: string;
  htmlUrl: string;
  publishedAt?: string;
  assets: WebReleaseAsset[];
}

export interface WebReleaseCheckResult {
  status: 'up-to-date' | 'update-available' | 'error';
  release?: WebGitHubRelease;
  errorMessage?: string;
}

export function normalizeVersionTag(raw: string): string {
  const trimmed = raw.trim();
  if (!trimmed) return '0.0.0';
  return trimmed.replace(/^[vV]+/, '').split('+')[0] || '0.0.0';
}

export function compareSemver(a: string, b: string): number {
  const cleanA = normalizeVersionTag(a);
  const cleanB = normalizeVersionTag(b);

  const dashA = cleanA.indexOf('-');
  const dashB = cleanB.indexOf('-');
  const coreA = (dashA >= 0 ? cleanA.slice(0, dashA) : cleanA)
    .split('.')
    .map((part) => Number.parseInt(part, 10) || 0);
  const coreB = (dashB >= 0 ? cleanB.slice(0, dashB) : cleanB)
    .split('.')
    .map((part) => Number.parseInt(part, 10) || 0);

  const len = Math.max(coreA.length, coreB.length);
  for (let i = 0; i < len; i++) {
    const numA = coreA[i] ?? 0;
    const numB = coreB[i] ?? 0;
    if (numA !== numB) return numA > numB ? 1 : -1;
  }

  const preA = dashA >= 0 ? cleanA.slice(dashA + 1) : '';
  const preB = dashB >= 0 ? cleanB.slice(dashB + 1) : '';
  if (!preA && !preB) return 0;
  if (!preA) return 1;
  if (!preB) return -1;
  return preA.localeCompare(preB);
}

export function isTrustedGitHubUrl(rawUrl: string): boolean {
  try {
    const parsed = new URL(rawUrl.trim());
    if (parsed.protocol !== 'https:') return false;
    const host = parsed.hostname.toLowerCase();
    return (
      host === 'github.com' ||
      host === 'api.github.com' ||
      host.endsWith('.githubusercontent.com')
    );
  } catch {
    return false;
  }
}

export async function fetchLatestGitHubRelease(options?: {
  force?: boolean;
  fetcher?: typeof fetch;
}): Promise<WebReleaseCheckResult> {
  const force = options?.force ?? false;
  const doFetch = options?.fetcher ?? fetch;

  if (!force && typeof sessionStorage !== 'undefined') {
    try {
      const raw = sessionStorage.getItem(SESSION_CACHE_KEY);
      if (raw) {
        const parsed = JSON.parse(raw) as { ts: number; release: WebGitHubRelease };
        if (Date.now() - parsed.ts < CACHE_TTL_MS && isTrustedGitHubUrl(parsed.release.htmlUrl)) {
          const newer = compareSemver(parsed.release.tagName, WEB_APP_VERSION) > 0;
          return {
            status: newer ? 'update-available' : 'up-to-date',
            release: parsed.release,
          };
        }
      }
    } catch {
      // Ignore corrupt session cache
    }
  }

  try {
    const res = await doFetch(GITHUB_RELEASES_API, {
      headers: { Accept: 'application/vnd.github+json' },
    });
    if (!res.ok) {
      return {
        status: 'error',
        errorMessage: `GitHub Releases returned HTTP ${res.status}`,
      };
    }

    const data = (await res.json()) as {
      tag_name?: string;
      html_url?: string;
      published_at?: string;
      prerelease?: boolean;
      draft?: boolean;
      assets?: Array<{ name?: string; browser_download_url?: string; size?: number }>;
    };

    if (data.draft || data.prerelease || !data.tag_name) {
      return { status: 'up-to-date' };
    }

    const htmlUrl = data.html_url && isTrustedGitHubUrl(data.html_url)
      ? data.html_url
      : GITHUB_RELEASES_URL;

    const release: WebGitHubRelease = {
      tagName: data.tag_name,
      normalizedVersion: normalizeVersionTag(data.tag_name),
      htmlUrl,
      publishedAt: data.published_at,
      assets: (data.assets ?? [])
        .filter(
          (a): a is { name: string; browser_download_url: string; size?: number } =>
            Boolean(a.name && a.browser_download_url && isTrustedGitHubUrl(a.browser_download_url))
        )
        .map((a) => ({
          name: a.name,
          downloadUrl: a.browser_download_url,
          size: a.size ?? 0,
        })),
    };

    if (typeof sessionStorage !== 'undefined') {
      try {
        sessionStorage.setItem(SESSION_CACHE_KEY, JSON.stringify({ ts: Date.now(), release }));
      } catch {
        // Ignore session storage errors
      }
    }

    const newer = compareSemver(release.tagName, WEB_APP_VERSION) > 0;
    return {
      status: newer ? 'update-available' : 'up-to-date',
      release,
    };
  } catch (err) {
    return {
      status: 'error',
      errorMessage: err instanceof Error ? err.message : 'Unable to reach GitHub Releases',
    };
  }
}
