import { describe, it, expect } from 'vitest';
import { CHANGELOG_ENTRIES, INKMD_VERSION } from '../src/core/changelog';

describe('InkMD offline changelog', () => {
  it('tracks the v1.0.5 release version and includes v1.0.5, v1.0.4, v1.0.2, v1.0.1, and v1.0.0', () => {
    expect(INKMD_VERSION).toBe('1.0.5');
    expect(CHANGELOG_ENTRIES.map((e) => e.version)).toEqual(['1.0.5', '1.0.4', '1.0.2', '1.0.1', '1.0.0']);
  });

  it('marks only the newest entry as latest and includes valid structured sections', () => {
    const latest = CHANGELOG_ENTRIES.filter((e) => e.isLatest);
    expect(latest).toHaveLength(1);
    expect(latest[0]?.version).toBe('1.0.5');

    for (const entry of CHANGELOG_ENTRIES) {
      expect(entry.date).toMatch(/^\d{4}-\d{2}-\d{2}$/);
      expect(entry.title.trim().length).toBeGreaterThan(0);
      expect(entry.summary.trim().length).toBeGreaterThan(0);
      expect(entry.sections.length).toBeGreaterThan(0);
      for (const section of entry.sections) {
        expect(section.items.length).toBeGreaterThan(0);
        for (const item of section.items) {
          expect(item.trim().length).toBeGreaterThan(0);
        }
      }
    }
  });
});
