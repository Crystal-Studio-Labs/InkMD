import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_info.dart';
import '../../core/theme.dart';
import 'download_progress_modal.dart';
import 'github_updater_service.dart';

Future<void> showGitHubUpdateDialog({
  required BuildContext context,
  required InkThemeSpec themeSpec,
  required GitHubUpdaterService updaterService,
  required GitHubRelease release,
  ReleaseAsset? matchedAsset,
}) async {
  final shouldDownload = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _GitHubUpdateDialog(
      themeSpec: themeSpec,
      updaterService: updaterService,
      release: release,
      matchedAsset: matchedAsset,
    ),
  );

  if (shouldDownload == true && matchedAsset != null && context.mounted) {
    await showDownloadProgressModal(
      context: context,
      themeSpec: themeSpec,
      updaterService: updaterService,
      release: release,
      asset: matchedAsset,
    );
  }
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

  Future<void> _onDownloadAndUpdate() async {
    final asset = widget.matchedAsset;
    if (asset == null) {
      await _openUrl(widget.release.htmlUrl);
      if (mounted) Navigator.pop(context, false);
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

    if (mounted) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.themeSpec;
    final asset = widget.matchedAsset;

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
        constraints: const BoxConstraints(maxWidth: 440),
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
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: t.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: t.border),
                ),
                child: Text(
                  'No matching platform installer asset found. Open GitHub Releases to download manually.',
                  style: TextStyle(color: t.textSecondary, fontSize: 12),
                ),
              ),
            if (_needsInstallPermission) ...[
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
                      child: Text(
                        'Allow',
                        style: TextStyle(color: t.accent, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await widget.updaterService.skipVersion(widget.release.tagName);
            if (context.mounted) Navigator.pop(context, false);
          },
          child: Text('Skip v${widget.release.normalizedVersion}', style: TextStyle(color: t.textMuted)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Later'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: t.accent, foregroundColor: Colors.white),
          onPressed: _onDownloadAndUpdate,
          icon: Icon(
            asset == null
                ? Icons.open_in_new
                : (widget.updaterService.currentPlatform == TargetPlatform.android
                    ? Icons.install_mobile
                    : Icons.download),
            size: 16,
          ),
          label: Text(asset == null ? 'Open Release' : 'Download & Update'),
        ),
      ],
    );
  }
}
