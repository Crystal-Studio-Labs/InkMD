import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_info.dart';
import '../../core/inkmd_logo.dart';
import '../../core/theme.dart';
import '../updater/update_coordinator.dart';

class AboutScreen extends StatelessWidget {
  static const String _privacyUrl = 'https://ink-md.vercel.app/privacy';
  static const String _termsUrl = 'https://ink-md.vercel.app/terms';
  static const String _dmcaUrl = 'https://ink-md.vercel.app/dmca';

  final InkThemeSpec themeSpec;
  final int docCount;
  final String? workspacePath;
  final bool driveConnected;
  final String? driveEmail;
  final String? updateStatusLabel;
  final ValueListenable<UpdateCoordinatorState>? updateStateListenable;
  final VoidCallback onReplayTutorial;
  final VoidCallback? onOpenSettings;
  final bool isModal;
  final VoidCallback? onClose;

  const AboutScreen({
    super.key,
    required this.themeSpec,
    this.docCount = 0,
    this.workspacePath,
    this.driveConnected = false,
    this.driveEmail,
    this.updateStatusLabel,
    this.updateStateListenable,
    required this.onReplayTutorial,
    this.onOpenSettings,
    this.isModal = false,
    this.onClose,
  });

  void _handleClose(BuildContext context) {
    if (onClose != null) {
      onClose!();
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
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

  Widget _buildPassiveUpdateRow(InkThemeSpec t) {
    Widget buildRow(String label, {bool ready = false}) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: ready ? t.accent.withAlpha(20) : t.background,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: ready ? t.accent.withAlpha(110) : t.border,
          ),
        ),
        child: Row(
          children: [
            Icon(
              ready ? Icons.system_update_alt_rounded : Icons.verified_outlined,
              size: 16,
              color: ready ? t.accent : const Color(0xFF10B981),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: ready ? t.accent : t.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final listenable = updateStateListenable;
    if (listenable != null) {
      return ValueListenableBuilder<UpdateCoordinatorState>(
        valueListenable: listenable,
        builder: (_, state, __) => buildRow(
          state.passiveStatusLabel,
          ready: state.isRestartReady,
        ),
      );
    }
    return buildRow(updateStatusLabel ?? 'Auto-updates enabled');
  }

  @override
  Widget build(BuildContext context) {
    final t = themeSpec;
    final platform = _platformBadge();

    final capabilities = [
      (
        icon: Icons.edit_note_rounded,
        title: 'Local-First Vault',
        body:
            'ID-keyed .md notes stored atomically on your device ($docCount active in vault) with corruption recovery and zero cloud lock-in.',
      ),
      (
        icon: Icons.functions_rounded,
        title: 'KaTeX, GFM & Mermaid',
        body:
            'CommonMark, GFM tables, interactive checklists, callouts, frontmatter, footnotes, LaTeX math, WikiLinks, and pure-Dart Mermaid diagrams.',
      ),
      (
        icon: Icons.palette_outlined,
        title: '9 Studio Palettes',
        body:
            '4 calibrated Light themes (Paper Light, Warm Cream, Solarized Light, Nord Light) and 5 Dark palettes with Follow System.',
      ),
      (
        icon: Icons.cloud_sync_outlined,
        title: 'Persistent Drive Sync',
        body: driveConnected
            ? 'Connected${driveEmail != null ? ' as $driveEmail' : ''} with coalesced background auto-sync and conflict preservation.'
            : 'Optional background sync to your personal InkMD/ Google Drive folder with silent session restore and tombstones.',
      ),
      (
        icon: Icons.terminal_rounded,
        title: 'CLI & Intent Opening',
        body:
            'Open .md, .markdown, .mkd, .mdx, and .txt files directly from desktop CLI args or Android content:// intents.',
      ),
      (
        icon: Icons.system_update_alt_rounded,
        title: 'Silent Signed Updates',
        body:
            'Zero-button background updates verified with Ed25519 signatures and SHA-256 checksums, ready on next launch.',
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
        title: 'Ed25519 & SHA-256 Guard',
        body:
            'Update manifests are verified via Ed25519 signatures and installers must pass exact size and SHA-256 checks before staging.',
      ),
      (
        icon: Icons.health_and_safety_outlined,
        title: 'Input & File Sanitization',
        body:
            'External file launches enforce 5 MB limits, strict UTF-8/NUL checks, sanitized filenames, and safe Markdown rendering.',
      ),
    ];

    if (isModal) {
      return Theme(
        data: t.toThemeData(),
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): () =>
                _handleClose(context),
          },
          child: Focus(
            autofocus: true,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 980,
                    maxHeight: 680,
                  ),
                  child: Material(
                    color: t.background,
                    elevation: t.isDark ? 18 : 12,
                    shadowColor: Colors.black.withAlpha(t.isDark ? 140 : 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: t.border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        _buildDesktopModalHeader(context, t),
                        Expanded(
                          child: _buildDesktopModalBody(
                            context,
                            t,
                            platform,
                            capabilities,
                            securityCards,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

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
                            child: InkMdLogo(
                              themeSpec: t,
                              size: 68,
                              borderRadius: 14,
                            ),
                          ),
                          ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: 200,
                              maxWidth: 640,
                            ),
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
                      const SizedBox(height: 16),
                      _buildPassiveUpdateRow(t),
                      const SizedBox(height: 16),
                      Divider(height: 1, color: t.border),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Icon(
                            Icons.flash_on_outlined,
                            size: 15,
                            color: t.accent,
                          ),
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
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: t.heading,
                              side: BorderSide(color: t.border),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(9),
                              ),
                            ),
                            onPressed: () {
                              if (Navigator.of(context).canPop()) {
                                Navigator.of(context).pop();
                              }
                              onReplayTutorial();
                            },
                            icon: Icon(
                              Icons.school_outlined,
                              size: 17,
                              color: t.accent,
                            ),
                            label: const Text(
                              'Replay Welcome Intro',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (onOpenSettings != null)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: t.textPrimary,
                                side: BorderSide(color: t.border),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(9),
                                ),
                              ),
                              onPressed: () {
                                if (Navigator.of(context).canPop()) {
                                  Navigator.of(context).pop();
                                }
                                onOpenSettings!();
                              },
                              icon: Icon(
                                Icons.tune_outlined,
                                size: 17,
                                color: t.textSecondary,
                              ),
                              label: const Text(
                                'Open Settings',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                _AboutSectionHeader(
                  label: 'CORE CAPABILITIES',
                  color: t.textMuted,
                ),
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
                        mainAxisExtent: 132,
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
                _AboutSectionHeader(
                  label: 'PRIVACY & SECURITY ARCHITECTURE',
                  color: t.textMuted,
                ),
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
                        mainAxisExtent: 132,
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
                                  Icon(
                                    card.icon,
                                    size: 18,
                                    color: const Color(0xFF10B981),
                                  ),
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
                      if (workspacePath != null) ...[
                        Text(
                          'Active Vault: $workspacePath',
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
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Legal & Privacy:',
                            style: TextStyle(
                              color: t.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          _LegalTextLink(
                            label: 'Privacy Policy',
                            color: t.textSecondary,
                            underlineColor: t.accent,
                            onTap: () => _openUrl(_privacyUrl),
                          ),
                          Text(
                            '·',
                            style: TextStyle(color: t.border, fontSize: 11),
                          ),
                          _LegalTextLink(
                            label: 'Terms of Service',
                            color: t.textSecondary,
                            underlineColor: t.accent,
                            onTap: () => _openUrl(_termsUrl),
                          ),
                          Text(
                            '·',
                            style: TextStyle(color: t.border, fontSize: 11),
                          ),
                          _LegalTextLink(
                            label: 'DMCA / Copyright',
                            color: t.textSecondary,
                            underlineColor: t.accent,
                            onTap: () => _openUrl(_dmcaUrl),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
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

  Widget _buildDesktopModalHeader(BuildContext context, InkThemeSpec t) {
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: t.surface,
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: Row(
        children: [
          InkMdLogo(themeSpec: t, size: 22, borderRadius: 6),
          const SizedBox(width: 9),
          Text(
            'About InkMD',
            style: TextStyle(
              color: t.heading,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: t.background,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: t.border),
            ),
            child: Text(
              'ESC',
              style: TextStyle(
                color: t.textMuted,
                fontFamily: 'monospace',
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Close (Esc)',
            onPressed: () => _handleClose(context),
            icon: Icon(
              Icons.close_rounded,
              size: 19,
              color: t.textSecondary,
            ),
            style: IconButton.styleFrom(
              minimumSize: const Size(32, 32),
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(7),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopModalBody(
    BuildContext context,
    InkThemeSpec t,
    ({String label, IconData icon}) platform,
    List<({IconData icon, String title, String body})> capabilities,
    List<({IconData icon, String title, String body})> securityCards,
  ) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Side-by-side Hero Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: t.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: 6,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: t.background,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: t.border),
                      ),
                      child: InkMdLogo(
                        themeSpec: t,
                        size: 64,
                        borderRadius: 12,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 7,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                InkAppInfo.appName,
                                style: TextStyle(
                                  color: t.heading,
                                  fontSize: 23,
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
                          const SizedBox(height: 6),
                          Text(
                            'Developed By ${InkAppInfo.developer} · ${InkAppInfo.licenseName}',
                            style: TextStyle(
                              color: t.accent,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Fast, local-first Markdown workspace uniting distraction-free editing, KaTeX mathematics, Mermaid diagrams, and user-owned Drive sync.',
                            style: TextStyle(
                              color: t.textSecondary,
                              fontSize: 12.5,
                              height: 1.48,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              SizedBox(
                width: 268,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildPassiveUpdateRow(t),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: t.heading,
                            side: BorderSide(color: t.border),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 9,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () {
                            _handleClose(context);
                            onReplayTutorial();
                          },
                          icon: Icon(
                            Icons.school_outlined,
                            size: 15,
                            color: t.accent,
                          ),
                          label: const Text(
                            'Replay Welcome Intro',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (onOpenSettings != null)
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: t.textPrimary,
                              side: BorderSide(color: t.border),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 9,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onPressed: () {
                              _handleClose(context);
                              onOpenSettings!();
                            },
                            icon: Icon(
                              Icons.tune_outlined,
                              size: 15,
                              color: t.textSecondary,
                            ),
                            label: const Text(
                              'Settings',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _AboutSectionHeader(label: 'FEATURES', color: t.textMuted),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: capabilities.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: 126,
          ),
          itemBuilder: (_, idx) {
            final cap = capabilities[idx];
            return _AboutInfoCard(
              t: t,
              icon: cap.icon,
              iconColor: t.accent,
              title: cap.title,
              body: cap.body,
            );
          },
        ),
        const SizedBox(height: 20),
        _AboutSectionHeader(
          label: 'PRIVACY & SECURITY ARCHITECTURE',
          color: t.textMuted,
        ),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: securityCards.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: 112,
          ),
          itemBuilder: (_, idx) {
            final card = securityCards[idx];
            return _AboutInfoCard(
              t: t,
              icon: card.icon,
              iconColor: const Color(0xFF10B981),
              title: card.title,
              body: card.body,
            );
          },
        ),
        const SizedBox(height: 20),
        _AboutSectionHeader(
          label: 'CREDITS, LINKS & LEGAL',
          color: t.textMuted,
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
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
                        Icon(Icons.groups_outlined, size: 17, color: t.accent),
                        const SizedBox(width: 7),
                        Text(
                          'Credits',
                          style: TextStyle(
                            color: t.heading,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '© 2026 ${InkAppInfo.developer}\nBuilt with Flutter, KaTeX-compatible math, and pure-Dart Mermaid.',
                      style: TextStyle(
                        color: t.textSecondary,
                        fontSize: 11.5,
                        height: 1.45,
                      ),
                    ),
                    if (workspacePath != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Vault: $workspacePath',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: t.textMuted,
                          fontFamily: 'monospace',
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Container(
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
                        Icon(Icons.link_rounded, size: 17, color: t.accent),
                        const SizedBox(width: 7),
                        Text(
                          'Project Links',
                          style: TextStyle(
                            color: t.heading,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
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
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Container(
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
                        Icon(Icons.gavel_outlined, size: 17, color: t.accent),
                        const SizedBox(width: 7),
                        Text(
                          'Legal & Privacy',
                          style: TextStyle(
                            color: t.heading,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        _LegalTextLink(
                          label: 'Privacy Policy',
                          color: t.textPrimary,
                          underlineColor: t.accent,
                          onTap: () => _openUrl(_privacyUrl),
                        ),
                        _LegalTextLink(
                          label: 'Terms of Service',
                          color: t.textPrimary,
                          underlineColor: t.accent,
                          onTap: () => _openUrl(_termsUrl),
                        ),
                        _LegalTextLink(
                          label: 'DMCA / Copyright',
                          color: t.textPrimary,
                          underlineColor: t.accent,
                          onTap: () => _openUrl(_dmcaUrl),
                        ),
                        _LegalTextLink(
                          label: 'Security Policy',
                          color: t.textSecondary,
                          underlineColor: t.accent,
                          onTap: () => _openUrl(InkAppInfo.securityUrl),
                        ),
                        _LegalTextLink(
                          label: InkAppInfo.licenseName,
                          color: t.textSecondary,
                          underlineColor: t.accent,
                          onTap: () => _openUrl(InkAppInfo.licenseUrl),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AboutInfoCard extends StatelessWidget {
  final InkThemeSpec t;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String body;

  const _AboutInfoCard({
    required this.t,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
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
              Icon(icon, size: 17, color: iconColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: t.heading,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Text(
              body,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: t.textSecondary,
                fontSize: 11.5,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegalTextLink extends StatelessWidget {
  final String label;
  final Color color;
  final Color underlineColor;
  final VoidCallback onTap;

  const _LegalTextLink({
    required this.label,
    required this.color,
    required this.underlineColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.underline,
            decorationColor: underlineColor.withAlpha(115),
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
