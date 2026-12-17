import 'package:flutter/material.dart';
import '../../core/app_info.dart';
import '../../core/changelog_data.dart';
import '../../core/theme.dart';
import '../updater/github_updater_service.dart';

enum SettingsSection {
  appearance,
  editor,
  storageAndSync,
  updates,
  changelog,
}

class SettingsScreen extends StatefulWidget {
  final InkColorTheme activeTheme;
  final double fontSize;
  final String? workspacePath;
  final int docCount;
  final bool driveConnected;
  final String? driveEmail;
  final ValueChanged<InkColorTheme> onChangeTheme;
  final ValueChanged<double> onChangeFontSize;
  final bool autoSave;
  final ValueChanged<bool>? onToggleAutoSave;
  final Future<void> Function() onChooseStorageFolder;
  final VoidCallback onOpenDriveSync;
  final VoidCallback onReplayTutorial;
  final UpdateCheckResult? initialUpdateResult;
  final Future<UpdateCheckResult> Function()? onCheckUpdates;
  final Future<void> Function(UpdateCheckResult result)? onOpenUpdateDialog;
  final SettingsSection initialSection;

  const SettingsScreen({
    super.key,
    required this.activeTheme,
    required this.fontSize,
    required this.workspacePath,
    required this.docCount,
    required this.driveConnected,
    required this.driveEmail,
    required this.onChangeTheme,
    required this.onChangeFontSize,
    this.autoSave = true,
    this.onToggleAutoSave,
    required this.onChooseStorageFolder,
    required this.onOpenDriveSync,
    required this.onReplayTutorial,
    this.initialUpdateResult,
    this.onCheckUpdates,
    this.onOpenUpdateDialog,
    this.initialSection = SettingsSection.appearance,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late InkColorTheme _selectedTheme;
  late double _fontSize;
  late bool _autoSave;
  late SettingsSection _activeSection;
  int _mobileTabIndex = 0; // 0 = Settings, 1 = Changelog
  UpdateCheckResult? _updateResult;
  bool _checkingUpdates = false;

  @override
  void initState() {
    super.initState();
    _selectedTheme = widget.activeTheme;
    _fontSize = widget.fontSize;
    _autoSave = widget.autoSave;
    _activeSection = widget.initialSection;
    _mobileTabIndex = widget.initialSection == SettingsSection.changelog ? 1 : 0;
    _updateResult = widget.initialUpdateResult;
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

  String _formatUpdateSubtitle() {
    final res = _updateResult;
    if (res == null) return 'Ready to check GitHub Releases';
    switch (res.outcome) {
      case UpdateCheckOutcome.updateAvailable:
        return 'New version v${res.release!.normalizedVersion} is available';
      case UpdateCheckOutcome.upToDate:
        return 'Up to date (v${InkAppInfo.version})';
      case UpdateCheckOutcome.skippedByUser:
        return 'Skipped v${res.release?.normalizedVersion ?? ''} · Tap Check Now to inspect';
      case UpdateCheckOutcome.skippedByCooldown:
        return 'Checked recently · v${InkAppInfo.version}';
      case UpdateCheckOutcome.error:
        return res.errorMessage ?? 'Unable to reach GitHub Releases';
    }
  }

  @override
  Widget build(BuildContext context) {
    final spec = InkMdThemes.specOf(_selectedTheme);

    return Theme(
      data: spec.toThemeData(),
      child: Scaffold(
        backgroundColor: spec.background,
        appBar: AppBar(
          backgroundColor: spec.surface,
          title: const Text(
            'Settings',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(height: 1, color: spec.border),
          ),
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 720) {
              return _buildWideLayout(spec);
            }
            return _buildMobileLayout(spec);
          },
        ),
      ),
    );
  }

  Widget _buildWideLayout(InkThemeSpec spec) {
    final navItems = [
      (
        section: SettingsSection.appearance,
        icon: Icons.palette_outlined,
        label: 'Appearance',
        hasBadge: false,
      ),
      (
        section: SettingsSection.editor,
        icon: Icons.text_fields_rounded,
        label: 'Editor',
        hasBadge: false,
      ),
      (
        section: SettingsSection.storageAndSync,
        icon: Icons.folder_copy_outlined,
        label: 'Storage & Sync',
        hasBadge: false,
      ),
      (
        section: SettingsSection.updates,
        icon: Icons.system_update_outlined,
        label: 'Updates',
        hasBadge: _updateResult?.hasUpdate == true,
      ),
      (
        section: SettingsSection.changelog,
        icon: Icons.history_rounded,
        label: 'Changelog',
        hasBadge: false,
      ),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: 224,
          decoration: BoxDecoration(
            color: spec.surface,
            border: Border(right: BorderSide(color: spec.border)),
          ),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Text(
                  'PREFERENCES',
                  style: TextStyle(
                    color: spec.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              for (final item in navItems) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: _RailNavTile(
                    spec: spec,
                    icon: item.icon,
                    label: item.label,
                    selected: _activeSection == item.section,
                    hasBadge: item.hasBadge,
                    onTap: () => setState(() {
                      _activeSection = item.section;
                      _mobileTabIndex = item.section == SettingsSection.changelog ? 1 : 0;
                    }),
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  _buildWideSectionBody(spec),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWideSectionBody(InkThemeSpec spec) {
    switch (_activeSection) {
      case SettingsSection.appearance:
        return _buildAppearanceSection(spec);
      case SettingsSection.editor:
        return _buildEditorSection(spec);
      case SettingsSection.storageAndSync:
        return _buildStorageAndSyncSection(spec);
      case SettingsSection.updates:
        return _buildUpdatesSection(spec);
      case SettingsSection.changelog:
        return _buildChangelogSection(spec);
    }
  }

  Widget _buildMobileLayout(InkThemeSpec spec) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: spec.surface,
            border: Border(bottom: BorderSide(color: spec.border)),
          ),
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: spec.background,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: spec.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _MobileSegmentedTab(
                    spec: spec,
                    label: 'Settings',
                    icon: Icons.tune_outlined,
                    selected: _mobileTabIndex == 0,
                    onTap: () => setState(() => _mobileTabIndex = 0),
                  ),
                ),
                Expanded(
                  child: _MobileSegmentedTab(
                    spec: spec,
                    label: 'Changelog',
                    icon: Icons.history_rounded,
                    selected: _mobileTabIndex == 1,
                    onTap: () => setState(() => _mobileTabIndex = 1),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: _mobileTabIndex == 0
              ? ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _buildAppearanceSection(spec),
                    const SizedBox(height: 22),
                    _buildEditorSection(spec),
                    const SizedBox(height: 22),
                    _buildStorageAndSyncSection(spec),
                    const SizedBox(height: 22),
                    _buildUpdatesSection(spec),
                    const SizedBox(height: 20),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _buildChangelogSection(spec),
                    const SizedBox(height: 20),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildAppearanceSection(InkThemeSpec spec) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Appearance',
          subtitle: 'Paper Light is the sole daylight theme, paired with 5 studio dark palettes.',
          spec: spec,
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 420 ? 2 : 1;
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                mainAxisExtent: 82,
              ),
              itemCount: InkMdThemes.all.length,
              itemBuilder: (_, idx) {
                final option = InkMdThemes.all[idx];
                final selected = option.id == _selectedTheme;
                return Material(
                  color: spec.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                    side: BorderSide(
                      color: selected ? option.accent : spec.border,
                      width: selected ? 1.8 : 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      setState(() => _selectedTheme = option.id);
                      widget.onChangeTheme(option.id);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: option.background,
                              borderRadius: BorderRadius.circular(8),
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
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        option.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: spec.heading,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: spec.background,
                                        borderRadius: BorderRadius.circular(5),
                                        border: Border.all(color: spec.border),
                                      ),
                                      child: Text(
                                        option.isDark ? 'DARK' : 'LIGHT',
                                        style: TextStyle(
                                          color: spec.textMuted,
                                          fontSize: 9,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  option.description,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: spec.textMuted, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                          if (selected) ...[
                            const SizedBox(width: 6),
                            Icon(Icons.check_circle_rounded, color: option.accent, size: 18),
                          ],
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
    );
  }

  Widget _buildEditorSection(InkThemeSpec spec) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Editor',
          subtitle: 'Adjust Markdown typography scale across editor and preview panes.',
          spec: spec,
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: spec.surface,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: spec.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Editor Font Size',
                    style: TextStyle(color: spec.heading, fontWeight: FontWeight.w600, fontSize: 13.5),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: spec.accent.withAlpha(24),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${_fontSize.round()} px',
                      style: TextStyle(
                        color: spec.accent,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              Slider(
                value: _fontSize,
                min: 12,
                max: 20,
                divisions: 8,
                activeColor: spec.accent,
                onChanged: (next) {
                  setState(() => _fontSize = next);
                  widget.onChangeFontSize(next);
                },
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: spec.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: spec.border),
                ),
                child: Text(
                  '# Markdown Preview Sample\n\$E = mc^2\$ · **Crystal Studio Labs**',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: _fontSize,
                    height: 1.5,
                    color: spec.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (widget.onToggleAutoSave != null) ...[
          const SizedBox(height: 12),
          Material(
            color: spec.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(11),
              side: BorderSide(color: spec.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: SwitchListTile(
              value: _autoSave,
              activeThumbColor: spec.accent,
              title: Text(
                'Auto-Save Changes',
                style: TextStyle(color: spec.heading, fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Automatically save edits to your vault and opened local .md files as you type',
                style: TextStyle(color: spec.textMuted, fontSize: 11.5),
              ),
              onChanged: (next) {
                setState(() => _autoSave = next);
                widget.onToggleAutoSave?.call(next);
              },
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStorageAndSyncSection(InkThemeSpec spec) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Storage & Sync',
          subtitle: 'Manage local .md storage, Google Drive sync, and onboarding walkthrough.',
          spec: spec,
        ),
        const SizedBox(height: 12),
        Material(
          color: spec.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
            side: BorderSide(color: spec.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ListTile(
                leading: Icon(Icons.folder_outlined, color: spec.accent),
                title: Text(
                  'Offline Notes Folder',
                  style: TextStyle(color: spec.heading, fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  widget.workspacePath ?? 'Default local app vault (${widget.docCount} notes)',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: spec.textMuted, fontFamily: 'monospace', fontSize: 11),
                ),
                trailing: TextButton(
                  onPressed: widget.onChooseStorageFolder,
                  child: Text('Choose', style: TextStyle(color: spec.accent, fontWeight: FontWeight.w700)),
                ),
              ),
              Divider(height: 1, color: spec.border),
              ListTile(
                leading: Icon(Icons.cloud_outlined, color: spec.accent),
                title: Text(
                  'Google Drive Sync',
                  style: TextStyle(color: spec.heading, fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  widget.driveConnected
                      ? 'Connected${widget.driveEmail != null ? ' (${widget.driveEmail})' : ''}'
                      : 'Not connected · Optional least-privilege drive.file sync',
                  style: TextStyle(color: spec.textMuted, fontSize: 11.5),
                ),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () {
                  if (Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  }
                  widget.onOpenDriveSync();
                },
              ),
              Divider(height: 1, color: spec.border),
              ListTile(
                leading: Icon(Icons.school_outlined, color: spec.accent),
                title: Text(
                  'Replay Welcome Intro',
                  style: TextStyle(color: spec.heading, fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Revisit themes, local vault storage, and Drive privacy guide',
                  style: TextStyle(color: spec.textMuted, fontSize: 11.5),
                ),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () {
                  if (Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  }
                  widget.onReplayTutorial();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildUpdatesSection(InkThemeSpec spec) {
    final hasUpdate = _updateResult?.hasUpdate == true && widget.onOpenUpdateDialog != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Updates',
          subtitle: 'Check GitHub Releases for SHA-256 verified desktop and Android installers.',
          spec: spec,
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: spec.surface,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: spec.border),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: spec.accent.withAlpha(24),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.system_update_outlined, color: spec.accent, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Installed: v${InkAppInfo.version} (Build ${InkAppInfo.buildNumber})',
                      style: TextStyle(
                        color: spec.heading,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _formatUpdateSubtitle(),
                      style: TextStyle(
                        color: _updateResult?.hasUpdate == true ? spec.accent : spec.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (_checkingUpdates)
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: spec.accent),
                )
              else if (hasUpdate)
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: spec.accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  ),
                  onPressed: () => widget.onOpenUpdateDialog!(_updateResult!),
                  child: const Text('Update', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                )
              else
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    backgroundColor: spec.accent.withAlpha(26),
                    foregroundColor: spec.accent,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  ),
                  onPressed: widget.onCheckUpdates != null ? _handleCheckUpdates : null,
                  child: const Text('Check Now', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildChangelogSection(InkThemeSpec spec) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Changelog',
          subtitle: 'Offline release history shipped with InkMD.',
          spec: spec,
        ),
        const SizedBox(height: 12),
        for (final entry in ChangelogData.entries) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: spec.surface,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: entry.isLatest ? spec.accent.withAlpha(110) : spec.border,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: entry.isLatest ? spec.accent : spec.background,
                        borderRadius: BorderRadius.circular(6),
                        border: entry.isLatest ? null : Border.all(color: spec.border),
                      ),
                      child: Text(
                        entry.version,
                        style: TextStyle(
                          color: entry.isLatest ? Colors.white : spec.heading,
                          fontFamily: 'monospace',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (entry.isLatest)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: spec.accent.withAlpha(24),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'CURRENT',
                          style: TextStyle(
                            color: spec.accent,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    Text(
                      entry.date,
                      style: TextStyle(
                        color: spec.textMuted,
                        fontFamily: 'monospace',
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  entry.title,
                  style: TextStyle(
                    color: spec.heading,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  entry.summary,
                  style: TextStyle(
                    color: spec.textSecondary,
                    fontSize: 12.5,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 12),
                for (final item in entry.items) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _ChangeTypeTag(type: item.type, spec: spec),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            item.text,
                            style: TextStyle(
                              color: spec.textPrimary,
                              fontSize: 12.5,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final InkThemeSpec spec;

  const _SectionHeader({
    required this.title,
    required this.subtitle,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: spec.heading,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: TextStyle(
            color: spec.textMuted,
            fontSize: 12,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

class _RailNavTile extends StatelessWidget {
  final InkThemeSpec spec;
  final IconData icon;
  final String label;
  final bool selected;
  final bool hasBadge;
  final VoidCallback onTap;

  const _RailNavTile({
    required this.spec,
    required this.icon,
    required this.label,
    required this.selected,
    required this.hasBadge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? spec.hover : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: selected ? spec.accent.withAlpha(110) : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: selected ? spec.accent : spec.textSecondary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: selected ? spec.heading : spec.textPrimary,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              if (hasBadge)
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: spec.accent,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MobileSegmentedTab extends StatelessWidget {
  final InkThemeSpec spec;
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _MobileSegmentedTab({
    required this.spec,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: selected ? spec.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: selected ? Colors.white : spec.textSecondary),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : spec.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChangeTypeTag extends StatelessWidget {
  final ChangelogChangeType type;
  final InkThemeSpec spec;

  const _ChangeTypeTag({required this.type, required this.spec});

  @override
  Widget build(BuildContext context) {
    final ({String label, Color color}) meta;
    switch (type) {
      case ChangelogChangeType.feature:
        meta = (label: 'NEW', color: spec.accent);
      case ChangelogChangeType.improvement:
        meta = (label: 'IMPROVED', color: const Color(0xFF0284C7));
      case ChangelogChangeType.fix:
        meta = (label: 'FIXED', color: const Color(0xFF10B981));
      case ChangelogChangeType.security:
        meta = (label: 'SECURITY', color: const Color(0xFF8B5CF6));
    }

    return Container(
      margin: const EdgeInsets.only(top: 2),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: meta.color.withAlpha(26),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: meta.color.withAlpha(80)),
      ),
      child: Text(
        meta.label,
        style: TextStyle(
          color: meta.color,
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}
