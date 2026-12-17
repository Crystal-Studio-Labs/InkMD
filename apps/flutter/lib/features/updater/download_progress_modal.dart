import 'dart:io';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_info.dart';
import '../../core/theme.dart';
import 'github_updater_service.dart';

Future<void> showDownloadProgressModal({
  required BuildContext context,
  required InkThemeSpec themeSpec,
  required GitHubUpdaterService updaterService,
  required GitHubRelease release,
  required ReleaseAsset asset,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => DownloadProgressModal(
      themeSpec: themeSpec,
      updaterService: updaterService,
      release: release,
      asset: asset,
    ),
  );
}

class DownloadProgressModal extends StatefulWidget {
  final InkThemeSpec themeSpec;
  final GitHubUpdaterService updaterService;
  final GitHubRelease release;
  final ReleaseAsset asset;

  const DownloadProgressModal({
    super.key,
    required this.themeSpec,
    required this.updaterService,
    required this.release,
    required this.asset,
  });

  @override
  State<DownloadProgressModal> createState() => _DownloadProgressModalState();
}

class _DownloadProgressModalState extends State<DownloadProgressModal> {
  static const _successGreen = Color(0xFF10B981);
  static const _errorRed = Color(0xFFDC2626);

  UpdateDownloadStage _stage = UpdateDownloadStage.fetchingChecksums;
  late DownloadProgress _progress;
  CancelToken? _cancelToken;
  bool _inProgress = false;
  bool _cancelling = false;
  bool _cancelled = false;
  String? _errorText;
  VerifiedDownloadResult? _result;
  Future<void>? _activeTask;

  @override
  void initState() {
    super.initState();
    _progress = DownloadProgress(
      ratio: 0,
      receivedBytes: 0,
      totalBytes: widget.asset.sizeBytes,
    );
    _startDownload();
  }

  @override
  void dispose() {
    if (_inProgress && _cancelToken != null && !_cancelToken!.isCancelled) {
      _cancelToken!.cancel();
    }
    super.dispose();
  }

  Future<void> _startDownload() async {
    final priorTask = _activeTask;
    if (priorTask != null) {
      await priorTask.catchError((_) {});
      if (!mounted) return;
    }

    final token = CancelToken();
    setState(() {
      _cancelToken = token;
      _inProgress = true;
      _cancelling = false;
      _cancelled = false;
      _errorText = null;
      _result = null;
      _stage = UpdateDownloadStage.fetchingChecksums;
      _progress = DownloadProgress(
        ratio: 0,
        receivedBytes: 0,
        totalBytes: widget.asset.sizeBytes,
      );
    });

    final task = () async {
      try {
        final result = await widget.updaterService.downloadVerifyAndInstall(
          release: widget.release,
          asset: widget.asset,
          cancelToken: token,
          onStage: (stage) {
            if (!mounted || token.isCancelled) return;
            setState(() => _stage = stage);
          },
          onProgress: (progress) {
            if (!mounted || token.isCancelled) return;
            setState(() => _progress = progress);
          },
        );
        if (!mounted || token.isCancelled) return;
        setState(() {
          _inProgress = false;
          _cancelling = false;
          _stage = UpdateDownloadStage.verifiedAndReady;
          _result = result;
        });
      } on DownloadCancelledException {
        if (!mounted) return;
        setState(() {
          _inProgress = false;
          _cancelling = false;
          _cancelled = true;
        });
      } catch (e) {
        if (!mounted) return;
        if (token.isCancelled) {
          setState(() {
            _inProgress = false;
            _cancelling = false;
            _cancelled = true;
          });
          return;
        }
        setState(() {
          _inProgress = false;
          _cancelling = false;
          _errorText = e.toString().replaceFirst('Bad state: ', '');
        });
      } finally {
        _activeTask = null;
      }
    }();

    _activeTask = task;
    await task;
  }

  void _cancelDownload() {
    if (_cancelling || !_inProgress) return;
    setState(() => _cancelling = true);
    _cancelToken?.cancel();
  }

  Future<void> _openContainingFolder(File file) async {
    final dirUri = Uri.directory(file.parent.path);
    await launchUrl(dirUri, mode: LaunchMode.externalApplication);
  }

  Future<void> _launchDesktopInstaller(File file) async {
    try {
      final launched = await widget.updaterService.launchDesktopInstaller(file);
      if (!mounted) return;
      if (launched) {
        Navigator.pop(context);
        if (!Platform.environment.containsKey('FLUTTER_TEST')) {
          exit(0);
        }
      } else {
        setState(
          () => _errorText = 'Could not launch installer directly. Use Open Folder instead.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = e.toString().replaceFirst('Bad state: ', ''));
    }
  }

  Future<void> _launchAndroidInstaller(File file) async {
    try {
      final launched = await widget.updaterService.launchAndroidInstaller(file);
      if (!mounted) return;
      if (!launched) {
        setState(
          () => _errorText =
              'Unable to open Android package installer. Check "Install unknown apps" permission.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = e.toString().replaceFirst('Bad state: ', ''));
    }
  }

  int get _activeStageIndex => _stage.index;

  @override
  Widget build(BuildContext context) {
    final t = widget.themeSpec;
    final totalBytes = _progress.totalBytes > 0 ? _progress.totalBytes : widget.asset.sizeBytes;
    final percentText = '${(_progress.ratio * 100).clamp(0, 100).toStringAsFixed(1)}%';
    final bytesText = totalBytes > 0
        ? '${formatBytes(_progress.receivedBytes)} / ${formatBytes(totalBytes)}'
        : formatBytes(_progress.receivedBytes);
    final speedText = formatTransferSpeedMb(_progress.bytesPerSecond);
    final etaText = 'ETA ${formatEtaSeconds(_progress.etaSeconds)}';
    final isAndroid = widget.updaterService.currentPlatform == TargetPlatform.android;

    return AlertDialog(
      backgroundColor: t.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: t.border),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: t.accent.withAlpha(24),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              _result != null ? Icons.verified_outlined : Icons.downloading_outlined,
              color: _result != null ? _successGreen : t.accent,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _result != null ? 'Update Ready' : 'Downloading Update',
                  style: TextStyle(color: t.heading, fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                Text(
                  'v${InkAppInfo.version} → v${widget.release.normalizedVersion} · ${widget.asset.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: t.accent,
                    fontSize: 11,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 480),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: t.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: t.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _StageRow(
                      themeSpec: t,
                      index: 0,
                      activeIndex: _activeStageIndex,
                      completed: _activeStageIndex > 0 || _result != null,
                      failed: _errorText != null && _activeStageIndex == 0,
                      cancelled: _cancelled && _activeStageIndex == 0,
                      title: '1. SHA256SUMS.txt',
                      subtitle: _activeStageIndex > 0 || _result != null
                          ? 'Signed checksum manifest fetched'
                          : 'Fetching release checksum manifest...',
                    ),
                    const SizedBox(height: 10),
                    _StageRow(
                      themeSpec: t,
                      index: 1,
                      activeIndex: _activeStageIndex,
                      completed: _activeStageIndex > 1 || _result != null,
                      failed: _errorText != null && _activeStageIndex == 1,
                      cancelled: _cancelled && _activeStageIndex == 1,
                      title: '2. Downloading',
                      subtitle: _activeStageIndex > 1 || _result != null
                          ? '$bytesText · Verified stream complete'
                          : '$percentText · $bytesText',
                    ),
                    if (_activeStageIndex == 1 &&
                        _result == null &&
                        !_cancelling &&
                        !_cancelled &&
                        _errorText == null) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: totalBytes > 0 ? _progress.ratio : null,
                          minHeight: 6,
                          color: t.accent,
                          backgroundColor: t.border,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '$percentText · $bytesText',
                            style: TextStyle(
                              color: t.textSecondary,
                              fontFamily: 'monospace',
                              fontSize: 10,
                            ),
                          ),
                          Text(
                            '$speedText · $etaText',
                            style: TextStyle(
                              color: t.accent,
                              fontFamily: 'monospace',
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    _StageRow(
                      themeSpec: t,
                      index: 2,
                      activeIndex: _activeStageIndex,
                      completed: _activeStageIndex > 2 || _result != null,
                      failed: _errorText != null && _activeStageIndex == 2,
                      cancelled: _cancelled && _activeStageIndex == 2,
                      title: '3. SHA-256 verification',
                      subtitle: _result != null
                          ? 'SHA-256 digest matches SHA256SUMS.txt'
                          : (_activeStageIndex == 2
                              ? 'Computing and verifying SHA-256 hash...'
                              : 'Waiting for download completion'),
                    ),
                    const SizedBox(height: 10),
                    _StageRow(
                      themeSpec: t,
                      index: 3,
                      activeIndex: _activeStageIndex,
                      completed: _result != null,
                      failed: _errorText != null && _activeStageIndex == 3,
                      cancelled: _cancelled && _activeStageIndex == 3,
                      title: '4. Verified & Ready',
                      subtitle: _result != null
                          ? (isAndroid
                              ? 'APK verified and ready to install'
                              : 'Package verified and saved to Updates folder')
                          : 'Awaiting integrity check',
                    ),
                  ],
                ),
              ),
              if (_result != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _successGreen.withAlpha(24),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _successGreen.withAlpha(90)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Verified SHA-256 Digest:',
                        style: TextStyle(
                          color: _successGreen,
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SelectableText(
                        _result!.sha256Hex,
                        style: TextStyle(
                          color: t.textSecondary,
                          fontFamily: 'monospace',
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (_cancelled) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: t.accent.withAlpha(20),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: t.accent.withAlpha(90)),
                  ),
                  child: Text(
                    'Download cancelled. Partial .part file removed.',
                    style: TextStyle(color: t.textPrimary, fontSize: 11),
                  ),
                ),
              ],
              if (_errorText != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _errorRed.withAlpha(20),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _errorRed.withAlpha(90)),
                  ),
                  child: Text(
                    _errorText!,
                    style: const TextStyle(color: _errorRed, fontSize: 11),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (_inProgress)
          TextButton(
            onPressed: _cancelling ? null : _cancelDownload,
            child: Text(_cancelling ? 'Cancelling...' : 'Cancel'),
          )
        else if (_result != null) ...[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          if (isAndroid)
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: t.accent,
                foregroundColor: Colors.white,
              ),
              onPressed: () => _launchAndroidInstaller(_result!.file),
              icon: const Icon(Icons.install_mobile, size: 16),
              label: const Text('Install APK'),
            )
          else if (widget.updaterService.isRunnableDesktopInstaller(_result!.file)) ...[
            TextButton.icon(
              onPressed: () => _openContainingFolder(_result!.file),
              icon: const Icon(Icons.folder_open, size: 16),
              label: const Text('Open Folder'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: t.accent,
                foregroundColor: Colors.white,
              ),
              onPressed: () => _launchDesktopInstaller(_result!.file),
              icon: const Icon(Icons.rocket_launch_outlined, size: 16),
              label: const Text('Launch Setup Wizard'),
            ),
          ] else
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: t.accent,
                foregroundColor: Colors.white,
              ),
              onPressed: () => _openContainingFolder(_result!.file),
              icon: const Icon(Icons.folder_open, size: 16),
              label: const Text('Open Folder'),
            ),
        ] else ...[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: t.accent,
              foregroundColor: Colors.white,
            ),
            onPressed: _startDownload,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Retry'),
          ),
        ],
      ],
    );
  }
}

class _StageRow extends StatelessWidget {
  final InkThemeSpec themeSpec;
  final int index;
  final int activeIndex;
  final bool completed;
  final bool failed;
  final bool cancelled;
  final String title;
  final String subtitle;

  const _StageRow({
    required this.themeSpec,
    required this.index,
    required this.activeIndex,
    required this.completed,
    required this.failed,
    required this.cancelled,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final isCurrent = index == activeIndex && !completed && !failed && !cancelled;
    Widget indicator;
    if (completed) {
      indicator = const Icon(Icons.check_circle, size: 18, color: Color(0xFF10B981));
    } else if (failed) {
      indicator = const Icon(Icons.error_outline, size: 18, color: Color(0xFFDC2626));
    } else if (cancelled) {
      indicator = Icon(Icons.cancel_outlined, size: 18, color: themeSpec.textMuted);
    } else if (isCurrent) {
      indicator = SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(strokeWidth: 2, color: themeSpec.accent),
      );
    } else {
      indicator = Icon(Icons.radio_button_unchecked, size: 18, color: themeSpec.textMuted);
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: indicator,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: completed || isCurrent ? themeSpec.heading : themeSpec.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                subtitle,
                style: TextStyle(
                  color: failed ? const Color(0xFFDC2626) : themeSpec.textMuted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
