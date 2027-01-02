import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'drive_sync_queue.dart';
import 'google_drive_sync.dart';

Future<void> showDriveConnectDialog({
  required BuildContext context,
  required GoogleDriveSyncService driveService,
  required String? lastStatusMessage,
  required Future<void> Function() onSyncPressed,
  required Future<void> Function() onDisconnectPressed,
  DriveSyncQueue? syncQueue,
  DateTime? lastSyncedAt,
  SyncBadgeState? badgeState,
  bool? autoSyncEnabled,
  Future<void> Function(bool enabled)? onAutoSyncChanged,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => DriveConnectDialog(
      driveService: driveService,
      lastStatusMessage: lastStatusMessage,
      onSyncPressed: onSyncPressed,
      onDisconnectPressed: onDisconnectPressed,
      syncQueue: syncQueue,
      lastSyncedAt: lastSyncedAt,
      badgeState: badgeState,
      autoSyncEnabled: autoSyncEnabled,
      onAutoSyncChanged: onAutoSyncChanged,
    ),
  );
}

class DriveConnectDialog extends StatefulWidget {
  final GoogleDriveSyncService driveService;
  final String? lastStatusMessage;
  final Future<void> Function() onSyncPressed;
  final Future<void> Function() onDisconnectPressed;
  final DriveSyncQueue? syncQueue;
  final DateTime? lastSyncedAt;
  final SyncBadgeState? badgeState;
  final bool? autoSyncEnabled;
  final Future<void> Function(bool enabled)? onAutoSyncChanged;

  const DriveConnectDialog({
    super.key,
    required this.driveService,
    required this.lastStatusMessage,
    required this.onSyncPressed,
    required this.onDisconnectPressed,
    this.syncQueue,
    this.lastSyncedAt,
    this.badgeState,
    this.autoSyncEnabled,
    this.onAutoSyncChanged,
  });

  @override
  State<DriveConnectDialog> createState() => _DriveConnectDialogState();
}

class _DriveConnectDialogState extends State<DriveConnectDialog> {
  static const _errorRed = Color(0xFFDC2626);
  static const _okGreen = Color(0xFF10B981);
  static const _pendingAmber = Color(0xFFF59E0B);
  static const _privacyUrl = 'https://ink-md.vercel.app/privacy';
  static const _termsUrl = 'https://ink-md.vercel.app/terms';

  Future<void> _openLegalUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  bool _busy = false;
  bool _isError = false;
  String? _statusMessage;
  bool? _localAutoSync;

  @override
  void initState() {
    super.initState();
    _statusMessage = widget.lastStatusMessage;
    _isError =
        _statusMessage != null && _statusMessage!.startsWith('Sync error:');
    _localAutoSync =
        widget.autoSyncEnabled ?? widget.syncQueue?.autoSyncEnabled;
  }

  String _formatLastSynced(DateTime? dt) {
    if (dt == null) return 'Not synced yet';
    final local = dt.toLocal();
    final diff = DateTime.now().difference(local);
    if (diff.inSeconds < 10) return 'Just now';
    if (diff.inMinutes < 1) return '${diff.inSeconds}s ago';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  ({String label, Color color}) _badgeStyle(SyncBadgeState state) {
    switch (state) {
      case SyncBadgeState.syncing:
        return (
          label: 'Syncing…',
          color: Theme.of(context).colorScheme.primary
        );
      case SyncBadgeState.synced:
        return (label: 'Synced', color: _okGreen);
      case SyncBadgeState.pending:
        return (label: 'Pending', color: _pendingAmber);
      case SyncBadgeState.error:
        return (label: 'Error', color: _errorRed);
      case SyncBadgeState.idle:
        return (label: 'Connected', color: _okGreen);
      case SyncBadgeState.disconnected:
        return (label: 'Offline', color: Theme.of(context).dividerColor);
    }
  }

  Future<void> _handleSync() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _isError = false;
      _statusMessage = null;
    });

    try {
      await widget.onSyncPressed();
      if (!mounted) return;
      final serviceError = widget.driveService.lastError;
      final serviceStatus = widget.driveService.lastStatus;
      setState(() {
        _busy = false;
        if (serviceError != null && serviceError.isNotEmpty) {
          _isError = true;
          _statusMessage = serviceError;
        } else if (serviceStatus != null && serviceStatus.isNotEmpty) {
          _isError = false;
          _statusMessage = serviceStatus;
        } else if (widget.driveService.isConnected) {
          _isError = false;
          _statusMessage = 'Google Drive sync complete.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _isError = true;
        _statusMessage = e.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _handleDisconnect() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _isError = false;
    });

    try {
      await widget.onDisconnectPressed();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _isError = false;
        _statusMessage =
            widget.driveService.lastStatus ?? 'Disconnected Google Drive';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _isError = true;
        _statusMessage = e.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final surface = Theme.of(context).colorScheme.surface;
    final border = Theme.of(context).dividerColor;
    final driveService = widget.driveService;
    final effectiveBadge = _busy
        ? SyncBadgeState.syncing
        : (widget.badgeState ??
            widget.syncQueue?.badgeState ??
            (driveService.isConnected
                ? SyncBadgeState.idle
                : SyncBadgeState.disconnected));
    final badge = _badgeStyle(effectiveBadge);
    final lastSynced = widget.lastSyncedAt ??
        widget.syncQueue?.lastSyncedAt ??
        driveService.lastSyncedAt;
    final showAutoSyncToggle = driveService.isConnected &&
        (widget.syncQueue != null || widget.onAutoSyncChanged != null);

    return AlertDialog(
      backgroundColor: surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: border),
      ),
      title: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border),
            ),
            child: const _GoogleDriveLogo(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'Google Drive Sync',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: effectiveBadge == SyncBadgeState.disconnected
                            ? border.withAlpha(60)
                            : badge.color.withAlpha(24),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: effectiveBadge == SyncBadgeState.disconnected
                              ? border
                              : badge.color.withAlpha(90),
                        ),
                      ),
                      child: Text(
                        badge.label,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: effectiveBadge == SyncBadgeState.disconnected
                              ? Theme.of(context).textTheme.bodySmall?.color
                              : badge.color,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Two-way OAuth vault sync with auto-refresh',
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).textTheme.bodySmall?.color,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: border),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      color: Colors.green,
                      size: 18,
                    ),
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
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ] else if (driveService.isConnected) ...[
                const SizedBox(height: 12),
                const Text(
                  'Connected to Google Drive',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ],
              if (driveService.isConnected) ...[
                const SizedBox(height: 6),
                Text(
                  'Last synced: ${_formatLastSynced(lastSynced)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).textTheme.bodySmall?.color,
                  ),
                ),
              ],
              if (showAutoSyncToggle) ...[
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: border),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Auto-Sync on Save',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              'Pushes edited notes ~2.5s after saving',
                              style: TextStyle(fontSize: 10),
                            ),
                          ],
                        ),
                      ),
                      Switch.adaptive(
                        value: _localAutoSync ?? true,
                        onChanged: (next) async {
                          setState(() => _localAutoSync = next);
                          if (widget.onAutoSyncChanged != null) {
                            await widget.onAutoSyncChanged!(next);
                          } else {
                            await widget.syncQueue?.setAutoSyncEnabled(next);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
              if (_busy) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: accent.withAlpha(18),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: accent.withAlpha(80)),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: accent,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          driveService.isConnected
                              ? 'Syncing notes with Google Drive...'
                              : 'Waiting for browser sign-in...',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (_statusMessage != null &&
                  _statusMessage!.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _isError
                        ? _errorRed.withAlpha(20)
                        : Theme.of(context).scaffoldBackgroundColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _isError ? _errorRed.withAlpha(90) : border,
                    ),
                  ),
                  child: SelectableText(
                    _statusMessage!,
                    style: TextStyle(
                      color: _isError ? _errorRed : null,
                      fontSize: 11,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 2,
                children: [
                  Text(
                    'Legal & Privacy:',
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).textTheme.bodySmall?.color,
                    ),
                  ),
                  InkWell(
                    onTap: () => _openLegalUrl(_privacyUrl),
                    child: Text(
                      'Privacy Policy',
                      style: TextStyle(
                        fontSize: 11,
                        color: accent,
                        decoration: TextDecoration.underline,
                        decorationColor: accent,
                      ),
                    ),
                  ),
                  Text(
                    '•',
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).textTheme.bodySmall?.color,
                    ),
                  ),
                  InkWell(
                    onTap: () => _openLegalUrl(_termsUrl),
                    child: Text(
                      'Terms',
                      style: TextStyle(
                        fontSize: 11,
                        color: accent,
                        decoration: TextDecoration.underline,
                        decorationColor: accent,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        if (driveService.isConnected)
          TextButton(
            onPressed: _busy ? null : _handleDisconnect,
            child: const Text(
              'Disconnect',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: accent,
            foregroundColor: Colors.white,
          ),
          onPressed: _busy ? null : _handleSync,
          icon: Icon(
            driveService.isConnected ? Icons.sync : Icons.login,
            size: 16,
          ),
          label: Text(
            driveService.isConnected ? 'Sync Now' : 'Sign in with Drive',
          ),
        ),
      ],
    );
  }
}

class _GoogleDriveLogo extends StatelessWidget {
  const _GoogleDriveLogo();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _GoogleDriveLogoPainter(),
    );
  }
}

class _GoogleDriveLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 24.0;
    final sy = size.height / 21.0;

    canvas.save();
    canvas.scale(sx, sy);

    // Left green ribbon
    final green = Path()
      ..moveTo(8.3, 1.0)
      ..lineTo(15.7, 1.0)
      ..lineTo(7.4, 15.2)
      ..lineTo(0.0, 15.2)
      ..close();
    canvas.drawPath(green, Paint()..color = const Color(0xFF00AC47));

    // Right yellow/amber ribbon
    final yellow = Path()
      ..moveTo(8.3, 1.0)
      ..lineTo(15.7, 1.0)
      ..lineTo(24.0, 15.2)
      ..lineTo(16.6, 15.2)
      ..close();
    canvas.drawPath(yellow, Paint()..color = const Color(0xFFFFBA00));

    // Top-right dark green overlap
    final topOverlap = Path()
      ..moveTo(8.3, 1.0)
      ..lineTo(15.7, 1.0)
      ..lineTo(12.0, 7.3)
      ..close();
    canvas.drawPath(topOverlap, Paint()..color = const Color(0xFF00832D));

    // Bottom blue bar
    final blue = Path()
      ..moveTo(3.7, 20.5)
      ..lineTo(20.3, 20.5)
      ..lineTo(24.0, 15.2)
      ..lineTo(0.0, 15.2)
      ..close();
    canvas.drawPath(blue, Paint()..color = const Color(0xFF2684FC));

    // Bottom-left deep blue fold
    final leftFold = Path()
      ..moveTo(0.0, 15.2)
      ..lineTo(7.4, 15.2)
      ..lineTo(3.7, 20.5)
      ..close();
    canvas.drawPath(leftFold, Paint()..color = const Color(0xFF0066DA));

    // Bottom-right red fold
    final rightFold = Path()
      ..moveTo(16.6, 15.2)
      ..lineTo(24.0, 15.2)
      ..lineTo(20.3, 20.5)
      ..close();
    canvas.drawPath(rightFold, Paint()..color = const Color(0xFFEA4335));

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
