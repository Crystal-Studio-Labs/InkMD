// @vitest-environment jsdom
import { describe, it, expect, vi, beforeEach } from 'vitest';
import React, { act } from 'react';
import { createRoot } from 'react-dom/client';
import { SettingsModal } from '../src/features/settings/SettingsModal';
import { DriveConnectModal } from '../src/features/sync/DriveConnectModal';
import { DownloadAppModal } from '../src/features/promo/DownloadAppModal';
import { FilesSidebar } from '../src/features/vault/FilesSidebar';
import { ToastContainer } from '../src/components/ToastContainer';
import { clearAllNotifications, pushNotification } from '../src/core/notifications';

(globalThis as unknown as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;

function mount(element: React.ReactElement) {
  const container = document.createElement('div');
  document.body.appendChild(container);
  const root = createRoot(container);
  act(() => {
    root.render(element);
  });
  return {
    container,
    unmount: () => {
      act(() => root.unmount());
      container.remove();
    },
  };
}

describe('DOM interactions & accessibility', () => {
  beforeEach(() => {
    document.body.innerHTML = '';
    clearAllNotifications();
  });

  it('SettingsModal supports Escape close, Light/Dark tabs, and Notifications toggles', () => {
    const onClose = vi.fn();
    const onToggleFollow = vi.fn();
    const onChangePrefs = vi.fn();

    const { container, unmount } = mount(
      <SettingsModal
        isOpen={true}
        theme="paper"
        followSystem={false}
        fontSize={14}
        lineHeight={1.75}
        showLineNumbers={true}
        syncScroll={true}
        docCount={2}
        onClose={onClose}
        onChangeTheme={() => {}}
        onToggleFollowSystem={onToggleFollow}
        onChangeFontSize={() => {}}
        onToggleLineNumbers={() => {}}
        onToggleSyncScroll={() => {}}
        onChangeNotificationPrefs={onChangePrefs}
        onRestoreWelcomeNote={() => {}}
      />
    );

    expect(container.querySelector('[role="dialog"]')?.getAttribute('aria-modal')).toBe('true');

    // Switch to Dark theme group tab
    const darkTab = Array.from(container.querySelectorAll('button')).find((b) =>
      b.textContent?.includes('Dark (5)')
    );
    expect(darkTab).toBeDefined();
    act(() => {
      darkTab?.click();
    });
    expect(container.textContent).toContain('Obsidian AMOLED');

    // Toggle Follow System
    const followCheckbox = container.querySelector(
      'input[aria-label="Follow System Theme"]'
    ) as HTMLInputElement;
    act(() => {
      followCheckbox.click();
    });
    expect(onToggleFollow).toHaveBeenCalledWith(true);

    // Open Notifications tab
    const notifTab = Array.from(container.querySelectorAll('button')).find((b) =>
      b.textContent?.trim() === 'Notifications'
    );
    act(() => {
      notifTab?.click();
    });
    expect(container.textContent).toContain('Drive Sync Alerts');
    expect(container.textContent).toContain('App / PWA Updates');
    expect(container.textContent).toContain('OS Background Alerts');

    // Press Escape to close
    act(() => {
      window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
    });
    expect(onClose).toHaveBeenCalledTimes(1);

    unmount();
  });

  it('DriveConnectModal & DownloadAppModal expose dialog ARIA attributes, metadata, and Escape handling', () => {
    const onCloseDrive = vi.fn();
    const drive = mount(
      <DriveConnectModal
        isOpen={true}
        connected={true}
        syncStatus="synced"
        email="crystal@example.com"
        lastSyncedAt="2027-01-01T12:00:00.000Z"
        autoSyncEnabled={true}
        hasClientId={true}
        onClose={onCloseDrive}
        onSync={() => {}}
        onDisconnect={() => {}}
      />
    );
    expect(drive.container.querySelector('[role="dialog"]')?.getAttribute('aria-modal')).toBe('true');
    expect(drive.container.textContent).toContain('crystal@example.com');
    expect(drive.container.textContent).toContain('Auto-Sync');
    act(() => {
      window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
    });
    expect(onCloseDrive).toHaveBeenCalledTimes(1);
    drive.unmount();

    const onCloseDownload = vi.fn();
    const dl = mount(<DownloadAppModal isOpen={true} onClose={onCloseDownload} />);
    expect(dl.container.querySelector('[role="dialog"]')?.getAttribute('aria-modal')).toBe('true');
    act(() => {
      window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
    });
    expect(onCloseDownload).toHaveBeenCalledTimes(1);
    dl.unmount();
  });

  it('FilesSidebar uses in-app themed Rename and Delete dialogs instead of window.prompt/confirm', () => {
    const onRename = vi.fn();
    const onDelete = vi.fn();
    const promptSpy = vi.spyOn(window, 'prompt');
    const confirmSpy = vi.spyOn(window, 'confirm');

    const { container, unmount } = mount(
      <FilesSidebar
        documents={[
          {
            id: 'd1',
            title: 'alpha',
            content: '# Alpha',
            createdAt: '2027-01-01T00:00:00Z',
            updatedAt: '2027-01-01T00:00:00Z',
          },
        ]}
        activeDocId="d1"
        onSelect={() => {}}
        onCreate={() => {}}
        onRename={onRename}
        onDelete={onDelete}
        onOpenDiskFile={() => {}}
        onClose={() => {}}
      />
    );

    const renameBtn = container.querySelector('button[aria-label="Rename alpha.md"]') as HTMLButtonElement;
    act(() => renameBtn.click());
    expect(promptSpy).not.toHaveBeenCalled();
    expect(container.querySelector('[role="dialog"]')?.textContent).toContain('Rename Note');

    const cancelRename = Array.from(container.querySelectorAll('button')).find((b) =>
      b.textContent?.trim() === 'Cancel'
    );
    act(() => cancelRename?.click());

    const deleteBtn = container.querySelector('button[aria-label="Delete alpha.md"]') as HTMLButtonElement;
    act(() => deleteBtn.click());
    expect(confirmSpy).not.toHaveBeenCalled();
    expect(container.querySelector('[role="dialog"]')?.textContent).toContain('Delete Note');

    const confirmDelete = Array.from(container.querySelectorAll<HTMLButtonElement>('[role="dialog"] button')).find((b) =>
      b.textContent?.trim() === 'Delete'
    );
    act(() => confirmDelete?.click());
    expect(onDelete).toHaveBeenCalledWith('d1');

    promptSpy.mockRestore();
    confirmSpy.mockRestore();
    unmount();
  });

  it('ToastContainer displays notifications respecting category preference toggles', () => {
    const { container, unmount } = mount(<ToastContainer />);
    act(() => {
      pushNotification({
        level: 'info',
        title: 'Suppressed Toast',
        category: 'driveSync',
        prefs: { driveSync: false, appUpdates: true, osAlerts: false },
      });
    });
    expect(container.textContent).not.toContain('Suppressed Toast');

    act(() => {
      pushNotification({
        level: 'success',
        title: 'Synced 2 notes',
        category: 'driveSync',
        prefs: { driveSync: true, appUpdates: true, osAlerts: false },
      });
    });
    expect(container.textContent).toContain('Synced 2 notes');
    unmount();
  });
});
