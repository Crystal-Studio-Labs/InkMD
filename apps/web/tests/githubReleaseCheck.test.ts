import { describe, it, expect } from 'vitest';
import {
  compareSemver,
  isTrustedGitHubUrl,
  fetchLatestGitHubRelease,
} from '../src/features/updater/githubReleaseCheck';

describe('githubReleaseCheck', () => {
  it('compares semantic versions properly', () => {
    expect(compareSemver('v1.0.1', '1.0.0')).toBeGreaterThan(0);
    expect(compareSemver('1.10.0', '1.2.0')).toBeGreaterThan(0);
    expect(compareSemver('1.0.0', '1.0.0')).toBe(0);
    expect(compareSemver('1.0.0-beta.1', '1.0.0')).toBeLessThan(0);
  });

  it('allows only HTTPS GitHub hosts', () => {
    expect(isTrustedGitHubUrl('https://github.com/Crystal-Studio-Labs/InkMD/releases')).toBe(true);
    expect(isTrustedGitHubUrl('https://objects.githubusercontent.com/asset')).toBe(true);
    expect(isTrustedGitHubUrl('http://github.com/Crystal-Studio-Labs/InkMD')).toBe(false);
    expect(isTrustedGitHubUrl('https://evil.example.com/fake.apk')).toBe(false);
  });

  it('detects newer GitHub releases and rejects untrusted URLs', async () => {
    const fakeFetch = async () =>
      ({
        ok: true,
        status: 200,
        json: async () => ({
          tag_name: 'v1.2.0',
          html_url: 'https://github.com/Crystal-Studio-Labs/InkMD/releases/tag/v1.2.0',
          assets: [
            {
              name: 'InkMD-v1.2.0-Android-Universal.apk',
              browser_download_url: 'https://github.com/Crystal-Studio-Labs/InkMD/releases/download/v1.2.0/InkMD.apk',
              size: 12345,
            },
            {
              name: 'malicious.apk',
              browser_download_url: 'https://evil.example.com/malicious.apk',
              size: 999,
            },
          ],
        }),
      }) as Response;

    const res = await fetchLatestGitHubRelease({ force: true, fetcher: fakeFetch });
    expect(res.status).toBe('update-available');
    expect(res.release?.normalizedVersion).toBe('1.2.0');
    expect(res.release?.assets).toHaveLength(1);
    expect(res.release?.assets[0].name).toBe('InkMD-v1.2.0-Android-Universal.apk');
  });

  it('returns error state gracefully when GitHub API fails', async () => {
    const failingFetch = async () => ({ ok: false, status: 403 } as Response);
    const res = await fetchLatestGitHubRelease({ force: true, fetcher: failingFetch });
    expect(res.status).toBe('error');
    expect(res.errorMessage).toContain('403');
  });
});
