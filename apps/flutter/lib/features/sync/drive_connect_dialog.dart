import 'package:flutter/material.dart';
import 'google_drive_sync.dart';

Future<void> showDriveConnectDialog({
  required BuildContext context,
  required GoogleDriveSyncService driveService,
  required String? lastStatusMessage,
  required Future<void> Function() onSyncPressed,
  required Future<void> Function() onDisconnectPressed,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) {
      final accent = Theme.of(ctx).colorScheme.primary;
      final surface = Theme.of(ctx).colorScheme.surface;
      final border = Theme.of(ctx).dividerColor;

      return AlertDialog(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: border),
        ),
        title: Row(
          children: [
            Icon(Icons.cloud_outlined, color: accent, size: 22),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Google Drive Sync',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(ctx).scaffoldBackgroundColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: border),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.verified_user_outlined, color: Colors.green, size: 18),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Least-Privilege Privacy (drive.file): InkMD only accesses .md notes inside its own dedicated InkMD/ folder. Other Drive files remain inaccessible.',
                        style: TextStyle(fontSize: 12, height: 1.5),
                      ),
                    ),
                  ],
                ),
              ),
              if (!driveService.isDesktopConfigured) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: accent.withAlpha(24),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: accent.withAlpha(90)),
                  ),
                  child: const Text(
                    'Desktop builds require --dart-define=GOOGLE_CLIENT_ID=<your-client-id> for OAuth PKCE loopback sign-in.',
                    style: TextStyle(fontSize: 11, fontFamily: 'monospace'),
                  ),
                ),
              ],
              if (driveService.connectedEmail != null) ...[
                const SizedBox(height: 12),
                Text(
                  'Signed in as: ${driveService.connectedEmail}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ],
              if (lastStatusMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  lastStatusMessage,
                  style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          if (driveService.isConnected)
            TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await onDisconnectPressed();
              },
              child: const Text('Disconnect', style: TextStyle(color: Colors.redAccent)),
            ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await onSyncPressed();
            },
            icon: const Icon(Icons.login, size: 16),
            label: Text(driveService.isConnected ? 'Sync Now' : 'Sign in with Drive'),
          ),
        ],
      );
    },
  );
}
