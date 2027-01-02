import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/app_info.dart';
import '../../core/inkmd_logo.dart';
import '../../core/theme.dart';

class WelcomeTutorialScreen extends StatefulWidget {
  final InkThemeSpec themeSpec;
  final bool followSystem;
  final String? workspacePath;
  final ValueChanged<InkColorTheme> onChangeTheme;
  final ValueChanged<bool>? onToggleFollowSystem;
  final Future<String?> Function() onChooseStorageFolder;
  final VoidCallback onFinish;

  const WelcomeTutorialScreen({
    super.key,
    required this.themeSpec,
    this.followSystem = false,
    required this.workspacePath,
    required this.onChangeTheme,
    this.onToggleFollowSystem,
    required this.onChooseStorageFolder,
    required this.onFinish,
  });

  @override
  State<WelcomeTutorialScreen> createState() => _WelcomeTutorialScreenState();
}

class _WelcomeTutorialScreenState extends State<WelcomeTutorialScreen> {
  static const int _totalSteps = 4;

  final PageController _pageController = PageController();
  int _pageIndex = 0;
  int _themeTabIndex = 0; // 0 = Light, 1 = Dark
  String? _selectedFolder;
  bool _hasCustomFolderSelection = false;
  bool _pickingFolder = false;

  @override
  void initState() {
    super.initState();
    _selectedFolder = widget.workspacePath;
    _themeTabIndex = widget.themeSpec.isDark ? 1 : 0;
  }

  @override
  void didUpdateWidget(covariant WelcomeTutorialScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_hasCustomFolderSelection &&
        widget.workspacePath != oldWidget.workspacePath) {
      _selectedFolder = widget.workspacePath;
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _grantOfflineFolder() async {
    setState(() => _pickingFolder = true);
    final chosen = await widget.onChooseStorageFolder();
    if (!mounted) return;
    setState(() {
      _pickingFolder = false;
      if (chosen != null) {
        _selectedFolder = chosen;
        _hasCustomFolderSelection = true;
      }
    });
  }

  void _goToStep(int index) {
    unawaited(
      _pageController.animateToPage(
        index.clamp(0, _totalSteps - 1),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.themeSpec;
    final isLast = _pageIndex == _totalSteps - 1;

    final pageView = PageView(
      controller: _pageController,
      onPageChanged: (idx) => setState(() => _pageIndex = idx),
      children: [
        _buildStepWelcome(t),
        _buildStepTheme(t),
        _buildStepStorage(t),
        _buildStepDriveSync(t),
      ],
    );

    return Scaffold(
      backgroundColor: t.background,
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 720) {
            final backdrop = Color.alphaBlend(
              t.isDark
                  ? Colors.black.withAlpha(80)
                  : Colors.black.withAlpha(14),
              t.background,
            );
            return AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              color: backdrop,
              child: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 920,
                        maxHeight: 640,
                      ),
                      child: Material(
                        color: t.background,
                        elevation: t.isDark ? 16 : 8,
                        shadowColor:
                            Colors.black.withAlpha(t.isDark ? 130 : 40),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(color: t.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                color: t.surface,
                                border: Border(
                                  bottom: BorderSide(color: t.border),
                                ),
                              ),
                              child: _buildTopBar(t),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 28,
                                  vertical: 8,
                                ),
                                child: pageView,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                color: t.surface,
                                border: Border(
                                  top: BorderSide(color: t.border),
                                ),
                              ),
                              child: _buildDesktopBottomControls(t, isLast),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }

          return AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            color: t.background,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
                child: Column(
                  children: [
                    _buildTopBar(t),
                    Expanded(child: pageView),
                    const SizedBox(height: 12),
                    _buildBottomControls(t, isLast),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTopBar(InkThemeSpec t) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkMdLogo(
                themeSpec: t,
                size: 28,
                borderRadius: 8,
              ),
              const SizedBox(width: 8),
              Text(
                'INK',
                style: TextStyle(
                  color: t.heading,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
              Text(
                'MD',
                style: TextStyle(
                  color: t.accent,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: t.border),
                  ),
                  child: Text(
                    'Step ${_pageIndex + 1} / $_totalSteps',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: t.textMuted,
                      fontSize: 11,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: widget.onFinish,
          child: Text(
            'Skip',
            style: TextStyle(color: t.textMuted, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _buildStepFrame({
    required double maxWidth,
    required Widget child,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (constraints.maxHeight - 24).clamp(0, double.infinity),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildStepWelcome(InkThemeSpec t) {
    return _buildStepFrame(
      maxWidth: 520,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: t.border, width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: t.accent.withAlpha(24),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: InkMdLogo(
              themeSpec: t,
              size: 76,
              borderRadius: 18,
            ),
          ),
          const SizedBox(height: 16),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: t.accent.withAlpha(22),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: t.accent.withAlpha(90)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.auto_awesome_outlined, size: 13, color: t.accent),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '${InkAppInfo.developer} · v${InkAppInfo.version}',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: t.accent,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Welcome to InkMD',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: t.heading,
              fontSize: 25,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'A fast, local-first Markdown workspace engineered for distraction-free writing, KaTeX mathematics, Mermaid diagrams, and cloud sync you own.',
            textAlign: TextAlign.center,
            style:
                TextStyle(color: t.textSecondary, fontSize: 14, height: 1.55),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              _FeaturePill(
                t: t,
                icon: Icons.description_outlined,
                title: 'Local-First .md',
                subtitle: 'Plain files on your device',
              ),
              _FeaturePill(
                t: t,
                icon: Icons.functions_rounded,
                title: 'KaTeX & Mermaid',
                subtitle: 'Math, tables & diagrams',
              ),
              _FeaturePill(
                t: t,
                icon: Icons.cloud_sync_outlined,
                title: 'Two-Way Sync',
                subtitle: 'Scoped Google Drive backup',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStepTheme(InkThemeSpec t) {
    final lightList = InkMdThemes.lightThemes;
    final darkList = InkMdThemes.darkThemes;
    final visibleThemes = _themeTabIndex == 0 ? lightList : darkList;

    return _buildStepFrame(
      maxWidth: 620,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: t.border),
            ),
            child: Icon(Icons.palette_outlined, size: 28, color: t.accent),
          ),
          const SizedBox(height: 16),
          Text(
            'Choose Your Theme',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: t.heading,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '4 calibrated Light palettes and 5 studio Dark palettes — tap any card to preview live.',
            textAlign: TextAlign.center,
            style:
                TextStyle(color: t.textSecondary, fontSize: 13.5, height: 1.5),
          ),
          const SizedBox(height: 14),
          if (widget.onToggleFollowSystem != null) ...[
            Material(
              color: t.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
                side: BorderSide(color: t.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: SwitchListTile(
                dense: true,
                value: widget.followSystem,
                activeThumbColor: t.accent,
                title: Text(
                  'Follow System',
                  style: TextStyle(
                    color: t.heading,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  'Match your OS light or dark appearance automatically',
                  style: TextStyle(color: t.textMuted, fontSize: 11.5),
                ),
                onChanged: widget.onToggleFollowSystem,
              ),
            ),
            const SizedBox(height: 12),
          ],
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: t.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _ThemeModeTab(
                    spec: t,
                    icon: Icons.light_mode_outlined,
                    label: 'Light (${lightList.length})',
                    selected: _themeTabIndex == 0,
                    onTap: () => setState(() => _themeTabIndex = 0),
                  ),
                ),
                Expanded(
                  child: _ThemeModeTab(
                    spec: t,
                    icon: Icons.dark_mode_outlined,
                    label: 'Dark (${darkList.length})',
                    selected: _themeTabIndex == 1,
                    onTap: () => setState(() => _themeTabIndex = 1),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 520
                  ? 2
                  : (constraints.maxWidth >= 340 ? 2 : 1);
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: visibleThemes.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  mainAxisExtent: 82,
                ),
                itemBuilder: (_, idx) {
                  final option = visibleThemes[idx];
                  final selected = option.id == t.id;
                  return Material(
                    color: selected ? t.hover : t.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: selected ? option.accent : t.border,
                        width: selected ? 2 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => widget.onChangeTheme(option.id),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: option.background,
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(color: option.border),
                              ),
                              child: Center(
                                child: Container(
                                  width: 13,
                                  height: 13,
                                  decoration: BoxDecoration(
                                    color: option.accent,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    option.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: t.heading,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    option.description,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: selected ? t.accent : t.textMuted,
                                      fontSize: 11,
                                      fontWeight: selected
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (selected)
                              Icon(
                                Icons.check_circle_rounded,
                                color: option.accent,
                                size: 17,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStepStorage(InkThemeSpec t) {
    final resolvedPath = _selectedFolder ?? 'Default local app vault';
    return _buildStepFrame(
      maxWidth: 480,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: t.border),
            ),
            child: Icon(Icons.folder_copy_outlined, size: 32, color: t.accent),
          ),
          const SizedBox(height: 20),
          Text(
            'Offline Vault & Storage',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: t.heading,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Your notes live locally on your device as standard .md files. Use the resolved vault folder below or choose a custom directory.',
            textAlign: TextAlign.center,
            style:
                TextStyle(color: t.textSecondary, fontSize: 14, height: 1.55),
          ),
          const SizedBox(height: 20),
          Container(
            width: double.infinity,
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
                    Icon(Icons.dns_outlined, size: 15, color: t.accent),
                    const SizedBox(width: 6),
                    Text(
                      'ACTIVE LOCAL VAULT PATH',
                      style: TextStyle(
                        color: t.textMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SelectableText(
                  resolvedPath,
                  style: TextStyle(
                    color: t.heading,
                    fontFamily: 'monospace',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _pickingFolder ? null : _grantOfflineFolder,
            style: OutlinedButton.styleFrom(
              foregroundColor: t.accent,
              side: BorderSide(color: t.accent.withAlpha(140)),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: const Icon(Icons.create_new_folder_outlined, size: 18),
            label: Text(
              _pickingFolder ? 'Selecting...' : 'Choose Folder',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepDriveSync(InkThemeSpec t) {
    return _buildStepFrame(
      maxWidth: 490,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: t.border),
            ),
            child: Icon(Icons.cloud_sync_outlined, size: 32, color: t.accent),
          ),
          const SizedBox(height: 20),
          Text(
            'Optional Google Drive Sync',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: t.heading,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Sync notes across devices on your own terms. InkMD works 100% offline, and Drive sync is completely optional.',
            textAlign: TextAlign.center,
            style:
                TextStyle(color: t.textSecondary, fontSize: 14, height: 1.55),
          ),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: t.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PrivacyPoint(
                  t: t,
                  icon: Icons.verified_user_outlined,
                  title: 'Least-Privilege drive.file Scope',
                  body:
                      'Access is strictly scoped to files inside your InkMD/ folder. Other Drive files stay invisible to InkMD.',
                ),
                Divider(height: 18, color: t.border),
                _PrivacyPoint(
                  t: t,
                  icon: Icons.sync_lock_outlined,
                  title: 'Conflict-Safe Two-Way Sync',
                  body:
                      'Concurrent offline edits are preserved as conflict copies rather than silently overwriting work.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Connect or disconnect anytime from the top bar or Settings.',
            textAlign: TextAlign.center,
            style: TextStyle(color: t.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopBottomControls(InkThemeSpec t, bool isLast) {
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              for (var i = 0; i < _totalSteps; i++)
                GestureDetector(
                  onTap: () => _goToStep(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    margin: const EdgeInsets.only(right: 6),
                    width: i == _pageIndex ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _pageIndex ? t.accent : t.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  'Developed By ${InkAppInfo.developer}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: t.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        if (_pageIndex > 0) ...[
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: t.textPrimary,
              side: BorderSide(color: t.border),
              minimumSize: const Size(86, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
            ),
            onPressed: () => _goToStep(_pageIndex - 1),
            child: const Text(
              'Back',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 10),
        ],
        SizedBox(
          height: 40,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: t.accent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 22),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
            ),
            onPressed: () {
              if (isLast) {
                widget.onFinish();
              } else {
                _goToStep(_pageIndex + 1);
              }
            },
            child: Text(
              isLast ? 'Start Writing' : 'Continue',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBottomControls(InkThemeSpec t, bool isLast) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(
            _totalSteps,
            (i) => GestureDetector(
              onTap: () => _goToStep(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: i == _pageIndex ? 24 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: i == _pageIndex ? t.accent : t.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Row(
            children: [
              if (_pageIndex > 0) ...[
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: t.textPrimary,
                    side: BorderSide(color: t.border),
                    minimumSize: const Size(86, 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () => _goToStep(_pageIndex - 1),
                  child: const Text(
                    'Back',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: t.accent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () {
                      if (isLast) {
                        widget.onFinish();
                      } else {
                        _goToStep(_pageIndex + 1);
                      }
                    },
                    child: Text(
                      isLast ? 'Start Writing' : 'Continue',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Developed By ${InkAppInfo.developer}',
          style: TextStyle(
            color: t.textMuted,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _ThemeModeTab extends StatelessWidget {
  final InkThemeSpec spec;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeModeTab({
    required this.spec,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? spec.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? Colors.white : spec.textSecondary,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? Colors.white : spec.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeaturePill extends StatelessWidget {
  final InkThemeSpec t;
  final IconData icon;
  final String title;
  final String subtitle;

  const _FeaturePill({
    required this.t,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 158,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: t.accent),
          const SizedBox(height: 7),
          Text(
            title,
            style: TextStyle(
              color: t.heading,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(
              color: t.textMuted,
              fontSize: 11,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

class _PrivacyPoint extends StatelessWidget {
  final InkThemeSpec t;
  final IconData icon;
  final String title;
  final String body;

  const _PrivacyPoint({
    required this.t,
    required this.icon,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: t.accent),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: t.heading,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                body,
                style: TextStyle(
                  color: t.textSecondary,
                  fontSize: 12,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
