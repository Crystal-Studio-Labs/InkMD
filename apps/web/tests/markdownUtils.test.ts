import { describe, it, expect } from 'vitest';
import { createHash } from 'node:crypto';
import {
  getWordCount,
  getCurrentDate,
  getCurrentTime,
  TABLE_TEMPLATE,
} from '../src/features/editor/markdownUtils';
import { computeContentHash, generateUniqueNoteTitle, type InkDocument } from '../src/features/vault/localStore';

describe('markdownUtils & cross-platform UTF-8 SHA-256 hash', () => {
  it('counts words accurately across whitespace, newlines, and empty input', () => {
    expect(getWordCount('')).toBe(0);
    expect(getWordCount('   \n\t  ')).toBe(0);
    expect(getWordCount('Hello world\nfrom   InkMD')).toBe(4);
  });

  it('formats current date/time and exposes a valid table template', () => {
    expect(getCurrentDate()).toMatch(/^\d{4}-\d{2}-\d{2}$/);
    expect(getCurrentTime().length).toBeGreaterThan(0);
    expect(TABLE_TEMPLATE).toContain('| Header 1 | Header 2 |');
  });

  it('computes exact UTF-8 SHA-256 matching Node crypto (and Flutter package:crypto)', () => {
    const samples = [
      '',
      'hello',
      '# InkMD v1.0.4\nLine 2',
      'Emoji 🚀✨🎉 & ZWJ 👨‍💻',
      'ଓଡ଼ିଆ ନମସ୍କାର — Devanagari नमस्ते — 日本語テスト',
      'a'.repeat(1000),
    ];

    for (const s of samples) {
      const expected = createHash('sha256').update(Buffer.from(s, 'utf8')).digest('hex');
      expect(computeContentHash(s)).toBe(expected);
    }
  });

  it('generates collision-free note titles even after earlier notes are deleted', () => {
    const docs: InkDocument[] = [
      { id: '1', title: 'note-1', content: '', createdAt: '', updatedAt: '' },
      { id: '3', title: 'note-3', content: '', createdAt: '', updatedAt: '' },
    ];
    expect(generateUniqueNoteTitle(docs, 'note')).toBe('note-2');
  });
});
