import { describe, it, expect } from 'vitest';
import { SLASH_COMMANDS } from '../src/features/editor/slashCommands';

describe('slashCommands', () => {
  it('provides expected slash commands starting with /', () => {
    const labels = SLASH_COMMANDS.map((c) => c.label);
    expect(labels).toContain('/table');
    expect(labels).toContain('/mermaid');
    expect(labels).toContain('/math');
    expect(labels).toContain('/note');
    expect(labels).toContain('/task');
    for (const cmd of SLASH_COMMANDS) {
      expect(cmd.label.startsWith('/')).toBe(true);
      expect(cmd.applyText.length).toBeGreaterThan(0);
    }
  });
});
