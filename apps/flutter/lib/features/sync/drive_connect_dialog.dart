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
    builder: (_) => DriveConnectDialog(
      driveService: driveService,
      lastStatusMessage: lastStatusMessage,
      onSyncPressed: onSyncPressed,
      onDisconnectPressed: onDisconnectPressed,
    ),
  );
}

class DriveConnectDialog extends StatefulWidget {
  final GoogleDriveSyncService driveService;
  final String? lastStatusMessage;
  final Future<void> Function() onSyncPressed;
  final Future<void> Function() onDisconnectPressed;

  const DriveConnectDialog({
    super.key,
    required this.driveService,
    required this.lastStatusMessage,
    required this.onSyncPressed,
    required this.onDisconnectPressed,
  });

  @override
  State<DriveConnectDialog> createState() => _DriveConnectDialogState();
}

class _DriveConnectDialogState extends State<DriveConnectDialog> {
  static const _errorRed = Color(0xFFDC2626);

  bool _busy = false;
  bool _isError = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _statusMessage = widget.lastStatusMessage;
    _isError = _statusMessage != null && _statusMessage!.startsWith('Sync error:');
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
        _statusMessage = widget.driveService.lastStatus ?? 'Disconnected Google Drive';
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
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: driveService.isConnected
                            ? const Color(0xFF10B981).withAlpha(24)
                            : border.withAlpha(60),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: driveService.isConnected
                              ? const Color(0xFF10B981).withAlpha(90)
                              : border,
                        ),
                      ),
                      child: Text(
                        driveService.isConnected ? 'Connected' : 'Offline',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: driveService.isConnected
                              ? const Color(0xFF10B981)
                              : Theme.of(context).textTheme.bodySmall?.color,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Two-way encrypted OAuth vault sync',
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
              ] else if (driveService.isConnected) ...[
                const SizedBox(height: 12),
                const Text(
                  'Connected to Google Drive (in-memory session)',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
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
                        child: CircularProgressIndicator(strokeWidth: 2, color: accent),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          driveService.isConnected
                              ? 'Syncing notes with Google Drive...'
                              : 'Waiting for browser sign-in...',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (_statusMessage != null && _statusMessage!.isNotEmpty) ...[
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
            child: const Text('Disconnect', style: TextStyle(color: Colors.redAccent)),
          ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: accent,
            foregroundColor: Colors.white,
          ),
          onPressed: _busy ? null : _handleSync,
          icon: Icon(driveService.isConnected ? Icons.sync : Icons.login, size: 16),
          label: Text(driveService.isConnected ? 'Sync Now' : 'Sign in with Drive'),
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
