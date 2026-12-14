import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_info.dart';
import '../../core/theme.dart';
import '../preview/markdown_preview.dart';
import 'github_updater_service.dart';

Future<void> showGitHubUpdateDialog({
  required BuildContext context,
  required InkThemeSpec themeSpec,
  required GitHubUpdaterService updaterService,
  required GitHubRelease release,
  ReleaseAsset? matchedAsset,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _GitHubUpdateDialog(
      themeSpec: themeSpec,
      updaterService: updaterService,
      release: release,
      matchedAsset: matchedAsset,
    ),
  );
}

class _GitHubUpdateDialog extends StatefulWidget {
  final InkThemeSpec themeSpec;
  final GitHubUpdaterService updaterService;
  final GitHubRelease release;
  final ReleaseAsset? matchedAsset;

  const _GitHubUpdateDialog({
    required this.themeSpec,
    required this.updaterService,
    required this.release,
    required this.matchedAsset,
  });

  @override
  State<_GitHubUpdateDialog> createState() => _GitHubUpdateDialogState();
}

class _GitHubUpdateDialogState extends State<_GitHubUpdateDialog> {
  bool _busy = false;
  double _progress = 0;
  int _received = 0;
  int _total = 0;
  String? _stageText;
  String? _errorText;
  VerifiedDownloadResult? _verifiedResult;
  bool _needsInstallPermission = false;

  @override
  void initState() {
    super.initState();
    _checkAndroidInstallPermission();
  }

  Future<void> _checkAndroidInstallPermission() async {
    if (!kIsWeb && widget.updaterService.currentPlatform == TargetPlatform.android) {
      final allowed = await widget.updaterService.canRequestPackageInstalls();
      if (mounted) {
        setState(() => _needsInstallPermission = !allowed);
      }
    }
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null && isTrustedGitHubUrl(url)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _startDownloadAndVerify() async {
    final asset = widget.matchedAsset;
    if (asset == null) {
      await _openUrl(widget.release.htmlUrl);
      return;
    }

    if (!kIsWeb && widget.updaterService.currentPlatform == TargetPlatform.android) {
      final allowed = await widget.updaterService.canRequestPackageInstalls();
      if (!allowed) {
        if (mounted) setState(() => _needsInstallPermission = true);
        await widget.updaterService.openUnknownAppSourcesSettings();
        return;
      }
    }

    setState(() {
      _busy = true;
      _progress = 0;
      _received = 0;
      _total = asset.sizeBytes;
      _errorText = null;
      _stageText = 'Starting download...';
    });

    try {
      final result = await widget.updaterService.downloadVerifyAndInstall(
        release: widget.release,
        asset: asset,
        onStageChange: (stage) {
          if (mounted) setState(() => _stageText = stage);
        },
        onProgress: (ratio, received, total) {
          if (mounted) {
            setState(() {
              _progress = ratio;
              _received = received;
              _total = total;
            });
          }
        },
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _verifiedResult = result;
        _stageText = 'SHA-256 verified cleanly';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _stageText = null;
        _errorText = e.toString().replaceFirst('Bad state: ', '');
      });
    }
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
      } else {
        setState(() => _errorText = 'Could not launch installer directly. Use Open Folder instead.');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = e.toString().replaceFirst('Bad state: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.themeSpec;
    final asset = widget.matchedAsset;
    final notes = widget.release.body.trim().isEmpty
        ? 'Latest stable GitHub release from ${InkAppInfo.developer}.'
        : widget.release.body.trim();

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
            child: Icon(Icons.system_update_outlined, color: t.accent, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Update Available',
                  style: TextStyle(color: t.heading, fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                Text(
                  'v${InkAppInfo.version} → v${widget.release.normalizedVersion}',
                  style: TextStyle(
                    color: t.accent,
                    fontSize: 12,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 380),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (asset != null)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: t.background,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: t.border),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.verified_user_outlined, color: t.accent, size: 17),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              asset.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: t.heading,
                                fontFamily: 'monospace',
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${formatBytes(asset.sizeBytes)} · SHA-256 checked',
                              style: TextStyle(color: t.textMuted, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              if (_needsInstallPermission && _verifiedResult == null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: t.accent.withAlpha(20),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: t.accent.withAlpha(90)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.security_outlined, size: 17, color: t.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Grant "Install unknown apps" permission so InkMD can hand off verified APKs directly.',
                          style: TextStyle(color: t.textPrimary, fontSize: 11),
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          await widget.updaterService.openUnknownAppSourcesSettings();
                          await _checkAndroidInstallPermission();
                        },
                        child: Text('Allow', style: TextStyle(color: t.accent, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                'Release Notes',
                style: TextStyle(
                  color: t.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: t.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: t.border),
                ),
                child: InkMarkdownPreview(
                  data: notes,
                  baseFontSize: 12,
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  backgroundColor: Colors.transparent,
                ),
              ),
              if (_busy || _stageText != null) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: _busy && _total > 0 ? _progress : (_verifiedResult != null ? 1.0 : null),
                  color: t.accent,
                  backgroundColor: t.border,
                ),
                const SizedBox(height: 6),
                Text(
                  _total > 0 && _busy
                      ? '${_stageText ?? ''} (${formatBytes(_received)} / ${formatBytes(_total)})'
                      : (_stageText ?? ''),
                  style: TextStyle(color: t.textMuted, fontFamily: 'monospace', fontSize: 11),
                ),
              ],
              if (_verifiedResult != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withAlpha(24),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF10B981).withAlpha(90)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Verified SHA-256 Digest:',
                        style: TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 11),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _verifiedResult!.sha256Hex,
                        style: TextStyle(color: t.textSecondary, fontFamily: 'monospace', fontSize: 10),
                      ),
                    ],
                  ),
                ),
              ],
              if (_errorText != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDC2626).withAlpha(20),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFDC2626).withAlpha(90)),
                  ),
                  child: Text(
                    _errorText!,
                    style: const TextStyle(color: Color(0xFFDC2626), fontSize: 11),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (!_busy && _verifiedResult == null)
          TextButton(
            onPressed: () async {
              await widget.updaterService.skipVersion(widget.release.tagName);
              if (context.mounted) Navigator.pop(context);
            },
            child: Text('Skip v${widget.release.normalizedVersion}', style: TextStyle(color: t.textMuted)),
          ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Later'),
        ),
        if (_verifiedResult != null && widget.updaterService.currentPlatform != TargetPlatform.android) ...[
          if (widget.updaterService.isRunnableDesktopInstaller(_verifiedResult!.file)) ...[
            TextButton.icon(
              onPressed: () => _openContainingFolder(_verifiedResult!.file),
              icon: const Icon(Icons.folder_open, size: 16),
              label: const Text('Open Folder'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: t.accent, foregroundColor: Colors.white),
              onPressed: () => _launchDesktopInstaller(_verifiedResult!.file),
              icon: const Icon(Icons.rocket_launch_outlined, size: 16),
              label: const Text('Launch Setup Wizard'),
            ),
          ] else
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: t.accent, foregroundColor: Colors.white),
              onPressed: () => _openContainingFolder(_verifiedResult!.file),
              icon: const Icon(Icons.folder_open, size: 16),
              label: const Text('Open Folder'),
            ),
        ] else
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: t.accent, foregroundColor: Colors.white),
            onPressed: _busy ? null : _startDownloadAndVerify,
            icon: Icon(
              widget.updaterService.currentPlatform == TargetPlatform.android
                  ? Icons.install_mobile
                  : Icons.download,
              size: 16,
            ),
            label: Text(
              asset == null
                  ? 'Open Release'
                  : widget.updaterService.currentPlatform == TargetPlatform.android
                      ? 'Download & Install'
                      : 'Download & Verify',
            ),
          ),
      ],
    );
  }
}
