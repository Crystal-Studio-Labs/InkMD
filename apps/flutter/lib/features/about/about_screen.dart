import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_info.dart';
import '../../core/theme.dart';
import '../updater/github_updater_service.dart';

class AboutScreen extends StatefulWidget {
  final InkThemeSpec themeSpec;
  final int docCount;
  final String? workspacePath;
  final bool driveConnected;
  final String? driveEmail;
  final VoidCallback onReplayTutorial;
  final UpdateCheckResult? initialUpdateResult;
  final Future<UpdateCheckResult> Function()? onCheckUpdates;
  final Future<void> Function(UpdateCheckResult result)? onOpenUpdateDialog;
  final VoidCallback? onOpenSettings;

  const AboutScreen({
    super.key,
    required this.themeSpec,
    this.docCount = 0,
    this.workspacePath,
    this.driveConnected = false,
    this.driveEmail,
    required this.onReplayTutorial,
    this.initialUpdateResult,
    this.onCheckUpdates,
    this.onOpenUpdateDialog,
    this.onOpenSettings,
  });

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  UpdateCheckResult? _updateResult;
  bool _checkingUpdates = false;

  @override
  void initState() {
    super.initState();
    _updateResult = widget.initialUpdateResult;
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _handleCheckUpdates() async {
    if (widget.onCheckUpdates == null || _checkingUpdates) return;
    setState(() => _checkingUpdates = true);
    final res = await widget.onCheckUpdates!();
    if (!mounted) return;
    setState(() {
      _checkingUpdates = false;
      _updateResult = res;
    });
    if (res.hasUpdate && widget.onOpenUpdateDialog != null) {
      await widget.onOpenUpdateDialog!(res);
    }
  }

  ({String label, IconData icon}) _platformBadge() {
    if (kIsWeb) {
      return (label: 'Web PWA', icon: Icons.public);
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.linux:
        return (label: 'Linux Desktop', icon: Icons.desktop_windows_outlined);
      case TargetPlatform.windows:
        return (label: 'Windows Desktop', icon: Icons.laptop_windows_outlined);
      case TargetPlatform.macOS:
        return (label: 'macOS Desktop', icon: Icons.laptop_mac_outlined);
      case TargetPlatform.android:
        return (label: 'Android Mobile', icon: Icons.phone_android_outlined);
      case TargetPlatform.iOS:
        return (label: 'iOS Mobile', icon: Icons.phone_iphone_outlined);
      case TargetPlatform.fuchsia:
        return (label: 'Fuchsia', icon: Icons.devices_outlined);
    }
  }

  String _updateStatusLabel() {
    final res = _updateResult;
    if (res == null) {
      return 'Installed v${InkAppInfo.version} · Verify against GitHub Releases';
    }
    switch (res.outcome) {
      case UpdateCheckOutcome.updateAvailable:
        return 'Update available: v${res.release!.normalizedVersion}';
      case UpdateCheckOutcome.upToDate:
        return 'You are running the latest version (v${InkAppInfo.version})';
      case UpdateCheckOutcome.skippedByUser:
        return 'Skipped v${res.release?.normalizedVersion ?? ''} · Tap Check Updates to review';
      case UpdateCheckOutcome.skippedByCooldown:
        return 'Recently checked · Running v${InkAppInfo.version}';
      case UpdateCheckOutcome.error:
        return res.errorMessage ?? 'Unable to reach GitHub Releases';
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.themeSpec;
    final platform = _platformBadge();

    final capabilities = [
      (
        icon: Icons.edit_note_rounded,
        title: 'Local-First Vault',
        body:
            'Multi-tab .md notes stored directly on your device (${widget.docCount} active in vault) with zero cloud lock-in.',
      ),
      (
        icon: Icons.functions_rounded,
        title: 'KaTeX & GFM Engine',
        body:
            'Full CommonMark, GFM tables, checklists, footnotes, inline/display LaTeX math, and syntax-highlighted code blocks.',
      ),
      (
        icon: Icons.palette_outlined,
        title: '6 Studio Palettes',
        body:
            'Paper Light daylight workspace paired with Midnight Dark, Nordic Slate, Obsidian AMOLED, Forest Pine, and Tokyo Dusk.',
      ),
      (
        icon: Icons.cloud_sync_outlined,
        title: 'Two-Way Drive Sync',
        body: widget.driveConnected
            ? 'Connected${widget.driveEmail != null ? ' as ${widget.driveEmail}' : ''} with deterministic conflict preservation.'
            : 'Optional background sync to your personal InkMD/ Google Drive folder with conflict-safe reconciliation.',
      ),
      (
        icon: Icons.terminal_rounded,
        title: 'CLI & File Associations',
        body:
            'Open .md, .markdown, .mdx, and .txt files directly from your desktop shell or file explorer.',
      ),
      (
        icon: Icons.system_update_alt_rounded,
        title: 'Verified Releases',
        body:
            'In-app GitHub Releases updater with 256 KB buffered downloads and strict SHA-256 checksum enforcement.',
      ),
    ];

    final securityCards = [
      (
        icon: Icons.lock_outline_rounded,
        title: 'Zero Central Note Database',
        body:
            'Crystal Studio Labs never stores or indexes your notes on third-party servers. Everything lives in your local vault or personal Drive.',
      ),
      (
        icon: Icons.verified_user_outlined,
        title: 'Least-Privilege drive.file OAuth',
        body:
            'Desktop PKCE loopback (127.0.0.1) and native Android sign-in request strictly scoped drive.file access limited to InkMD/ files.',
      ),
      (
        icon: Icons.shield_outlined,
        title: 'SHA-256 Supply-Chain Guard',
        body:
            'Installers and APKs download strictly from verified HTTPS GitHub hosts and must match SHA256SUMS.txt before execution.',
      ),
      (
        icon: Icons.health_and_safety_outlined,
        title: 'Input & File Sanitization',
        body:
            'External file launches enforce 5 MB limits, UTF-8/NUL checks, sanitized Drive filenames, and safe link/Markdown rendering.',
      ),
    ];

    return Theme(
      data: t.toThemeData(),
      child: Scaffold(
        backgroundColor: t.background,
        appBar: AppBar(
          backgroundColor: t.surface,
          title: const Text(
            'About InkMD',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(height: 1, color: t.border),
          ),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // Hero Card
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: t.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 18,
                        runSpacing: 16,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: t.background,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: t.border),
                              boxShadow: [
                                BoxShadow(
                                  color: t.accent.withAlpha(22),
                                  blurRadius: 18,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.asset(
                                'assets/images/inkmd_logo.png',
                                width: 68,
                                height: 68,
                              ),
                            ),
                          ),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minWidth: 220, maxWidth: 640),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      InkAppInfo.appName,
                                      style: TextStyle(
                                        color: t.heading,
                                        fontSize: 24,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                    _BadgePill(
                                      label: 'v${InkAppInfo.version}',
                                      bg: t.accent.withAlpha(26),
                                      border: t.accent.withAlpha(110),
                                      fg: t.accent,
                                      mono: true,
                                    ),
                                    _BadgePill(
                                      label: 'Build ${InkAppInfo.buildNumber}',
                                      bg: t.background,
                                      border: t.border,
                                      fg: t.textSecondary,
                                      mono: true,
                                    ),
                                    _BadgePill(
                                      icon: platform.icon,
                                      label: platform.label,
                                      bg: t.background,
                                      border: t.border,
                                      fg: t.heading,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Developed By ${InkAppInfo.developer}',
                                  style: TextStyle(
                                    color: t.accent,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Fast, local-first Markdown workspace for Web, Desktop, and Mobile — uniting distraction-free editing, KaTeX mathematics, and user-owned Drive sync.',
                                  style: TextStyle(
                                    color: t.textSecondary,
                                    fontSize: 13,
                                    height: 1.55,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Divider(height: 1, color: t.border),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Icon(Icons.flash_on_outlined, size: 15, color: t.accent),
                          const SizedBox(width: 6),
                          Text(
                            'QUICK ACTIONS',
                            style: TextStyle(
                              color: t.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: t.accent,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                            ),
                            onPressed: widget.onCheckUpdates == null || _checkingUpdates
                                ? null
                                : _handleCheckUpdates,
                            icon: _checkingUpdates
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.system_update_outlined, size: 17),
                            label: Text(
                              _checkingUpdates ? 'Checking...' : 'Check Updates',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (_updateResult?.hasUpdate == true && widget.onOpenUpdateDialog != null)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: t.accent,
                                side: BorderSide(color: t.accent),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                              ),
                              onPressed: () => widget.onOpenUpdateDialog!(_updateResult!),
                              icon: const Icon(Icons.download_outlined, size: 17),
                              label: Text(
                                'Install v${_updateResult!.release!.normalizedVersion}',
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                              ),
                            ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: t.heading,
                              side: BorderSide(color: t.border),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                            ),
                            onPressed: () {
                              if (Navigator.of(context).canPop()) {
                                Navigator.of(context).pop();
                              }
                              widget.onReplayTutorial();
                            },
                            icon: Icon(Icons.school_outlined, size: 17, color: t.accent),
                            label: const Text(
                              'Replay Welcome Intro',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                          ),
                          if (widget.onOpenSettings != null)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: t.textPrimary,
                                side: BorderSide(color: t.border),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                              ),
                              onPressed: () {
                                if (Navigator.of(context).canPop()) {
                                  Navigator.of(context).pop();
                                }
                                widget.onOpenSettings!();
                              },
                              icon: Icon(Icons.tune_outlined, size: 17, color: t.textSecondary),
                              label: const Text(
                                'Open Settings',
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _updateStatusLabel(),
                        style: TextStyle(
                          color: _updateResult?.hasUpdate == true ? t.accent : t.textMuted,
                          fontSize: 11.5,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),
                _AboutSectionHeader(label: 'CORE CAPABILITIES', color: t.textMuted),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = constraints.maxWidth >= 640 ? 2 : 1;
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: capabilities.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        mainAxisExtent: 126,
                      ),
                      itemBuilder: (_, idx) {
                        final cap = capabilities[idx];
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: t.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: t.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(cap.icon, size: 18, color: t.accent),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      cap.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: t.heading,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Expanded(
                                child: Text(
                                  cap.body,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: t.textSecondary,
                                    fontSize: 12,
                                    height: 1.45,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),

                const SizedBox(height: 24),
                _AboutSectionHeader(label: 'PRIVACY & SECURITY ARCHITECTURE', color: t.textMuted),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = constraints.maxWidth >= 640 ? 2 : 1;
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: securityCards.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        mainAxisExtent: 126,
                      ),
                      itemBuilder: (_, idx) {
                        final card = securityCards[idx];
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: t.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: t.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(card.icon, size: 18, color: const Color(0xFF10B981)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      card.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: t.heading,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Expanded(
                                child: Text(
                                  card.body,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: t.textSecondary,
                                    fontSize: 12,
                                    height: 1.45,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),

                const SizedBox(height: 24),
                _AboutSectionHeader(label: 'LINKS & LEGAL', color: t.textMuted),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: t.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.workspacePath != null) ...[
                        Text(
                          'Active Vault: ${widget.workspacePath}',
                          style: TextStyle(
                            color: t.textMuted,
                            fontFamily: 'monospace',
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _ExternalLinkChip(
                            icon: Icons.public,
                            label: 'Web App',
                            t: t,
                            onTap: () => _openUrl(InkAppInfo.webAppUrl),
                          ),
                          _ExternalLinkChip(
                            icon: Icons.code_rounded,
                            label: 'GitHub',
                            t: t,
                            onTap: () => _openUrl(InkAppInfo.githubRepoUrl),
                          ),
                          _ExternalLinkChip(
                            icon: Icons.new_releases_outlined,
                            label: 'Releases',
                            t: t,
                            onTap: () => _openUrl(InkAppInfo.releasesPageUrl),
                          ),
                          _ExternalLinkChip(
                            icon: Icons.gavel_outlined,
                            label: InkAppInfo.licenseName,
                            t: t,
                            onTap: () => _openUrl(InkAppInfo.licenseUrl),
                          ),
                          _ExternalLinkChip(
                            icon: Icons.security_outlined,
                            label: 'Security Policy',
                            t: t,
                            onTap: () => _openUrl(InkAppInfo.securityUrl),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        '© 2026 ${InkAppInfo.developer} · ${InkAppInfo.packageId} · ${InkAppInfo.licenseName}',
                        style: TextStyle(color: t.textMuted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AboutSectionHeader extends StatelessWidget {
  final String label;
  final Color color;

  const _AboutSectionHeader({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        color: color,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.2,
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  final IconData? icon;
  final String label;
  final Color bg;
  final Color border;
  final Color fg;
  final bool mono;

  const _BadgePill({
    this.icon,
    required this.label,
    required this.bg,
    required this.border,
    required this.fg,
    this.mono = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              fontFamily: mono ? 'monospace' : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _ExternalLinkChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final InkThemeSpec t;
  final VoidCallback onTap;

  const _ExternalLinkChip({
    required this.icon,
    required this.label,
    required this.t,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: t.background,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: t.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: t.accent),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: t.textPrimary,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.open_in_new, size: 11, color: t.textMuted),
          ],
        ),
      ),
    );
  }
}
