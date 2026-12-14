import { describe, it, expect } from 'vitest';
import { escapeDriveQueryValue, sanitizeDriveFilename } from '../src/features/sync/googleDriveSync';
import { escapeHtml, sanitizeExportFilename } from '../src/features/export/exportUtils';
import { isSafeHref } from '../src/features/preview/MarkdownPreview';

describe('security guards', () => {
  it('escapes single quotes and backslashes in Google Drive queries', () => {
    expect(escapeDriveQueryValue("my'note\\test")).toBe("my\\'note\\\\test");
  });

  it('sanitizes path traversal and invalid characters in Drive & export filenames', () => {
    expect(sanitizeDriveFilename('../../secret/../../note.md')).toBe('____secret_____note');
    expect(sanitizeExportFilename('<script>alert(1)</script>')).toBe('_script_alert(1)__script_');
    expect(sanitizeDriveFilename('')).toBe('untitled');
  });

  it('escapes HTML entities cleanly', () => {
    expect(escapeHtml(`<title>"'&`)).toBe('&lt;title&gt;&quot;&#39;&amp;');
  });

  it('allows safe protocols and blocks javascript:/data: XSS URLs', () => {
    expect(isSafeHref('https://ink-md.vercel.app')).toBe(true);
    expect(isSafeHref('mailto:team@example.com')).toBe(true);
    expect(isSafeHref('#section')).toBe(true);
    expect(isSafeHref('javascript:alert(1)')).toBe(false);
    expect(isSafeHref('data:text/html,<script>alert(1)</script>')).toBe(false);
  });
});
