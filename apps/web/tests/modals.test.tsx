import { describe, it, expect } from 'vitest';
import React from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { SettingsModal } from '../src/features/settings/SettingsModal';
import { AboutModal } from '../src/features/about/AboutModal';
import { INK_THEMES } from '../src/core/theme';

describe('SettingsModal and AboutModal separation', () => {
  const baseSettingsProps = {
    isOpen: true,
    theme: 'paper' as const,
    fontSize: 14,
    showLineNumbers: true,
    syncScroll: true,
    docCount: 3,
    onClose: () => {},
    onChangeTheme: () => {},
    onChangeFontSize: () => {},
    onToggleLineNumbers: () => {},
    onToggleSyncScroll: () => {},
    onRestoreWelcomeNote: () => {},
  };

  it('renders SettingsModal with 4 tabs, 6 themes, offline changelog, and zero About or update buttons', () => {
    const appearanceHtml = renderToStaticMarkup(<SettingsModal {...baseSettingsProps} />);
    expect(appearanceHtml).toContain('Appearance');
    expect(appearanceHtml).toContain('Editor');
    expect(appearanceHtml).toContain('Workspace');
    expect(appearanceHtml).toContain('Changelog');

    for (const theme of INK_THEMES) {
      expect(appearanceHtml).toContain(theme.label);
    }

    expect(appearanceHtml).not.toContain('About InkMD');
    expect(appearanceHtml).not.toContain('Check for Updates');
    expect(appearanceHtml).not.toContain('PolyForm Noncommercial');

    const changelogHtml = renderToStaticMarkup(
      <SettingsModal {...baseSettingsProps} initialTab="changelog" />
    );
    expect(changelogHtml).toContain('v1.0.2');
    expect(changelogHtml).toContain('v1.0.1');
    expect(changelogHtml).toContain('v1.0.0');
    expect(changelogHtml).not.toContain('Check for Updates');
  });

  it('renders dedicated AboutModal with v1.0.2 hero, Crystal Studio Labs, privacy breakdown, drive.file, and static links', () => {
    const html = renderToStaticMarkup(
      <AboutModal isOpen={true} docCount={3} onClose={() => {}} />
    );

    expect(html).toContain('About InkMD');
    expect(html).toContain('v1.0.2');
    expect(html).toContain('Crystal Studio Labs');
    expect(html).toContain('IndexedDB');
    expect(html).toContain('drive.file');
    expect(html).toContain('https://github.com/Crystal-Studio-Labs/InkMD/releases');
    expect(html).toContain('https://github.com/Crystal-Studio-Labs/InkMD');
    expect(html).toContain('PolyForm Noncommercial 1.0.0');
    expect(html).toContain('Security Policy');
    expect(html).not.toContain('Check for Updates');
  });
});
