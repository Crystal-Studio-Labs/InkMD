import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_info.dart';
import '../../core/theme.dart';
import '../updater/github_updater_service.dart';

class SettingsScreen extends StatefulWidget {
  final InkColorTheme activeTheme;
  final double fontSize;
  final String? workspacePath;
  final int docCount;
  final bool driveConnected;
  final String? driveEmail;
  final ValueChanged<InkColorTheme> onChangeTheme;
  final ValueChanged<double> onChangeFontSize;
  final Future<void> Function() onChooseStorageFolder;
  final VoidCallback onOpenDriveSync;
  final VoidCallback onReplayTutorial;
  final UpdateCheckResult? initialUpdateResult;
  final Future<UpdateCheckResult> Function()? onCheckUpdates;
  final Future<void> Function(UpdateCheckResult result)? onOpenUpdateDialog;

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
    required this.onChooseStorageFolder,
    required this.onOpenDriveSync,
    required this.onReplayTutorial,
    this.initialUpdateResult,
    this.onCheckUpdates,
    this.onOpenUpdateDialog,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late InkColorTheme _selectedTheme;
  late double _fontSize;
  UpdateCheckResult? _updateResult;
  bool _checkingUpdates = false;

  @override
  void initState() {
    super.initState();
    _selectedTheme = widget.activeTheme;
    _fontSize = widget.fontSize;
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

  String _formatUpdateSubtitle() {
    final res = _updateResult;
    if (res == null) return 'Installed: v${InkAppInfo.version} · GitHub Releases';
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

    return Scaffold(
      backgroundColor: spec.background,
      appBar: AppBar(
        title: const Text('Settings & About', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: spec.border),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _SectionTitle(label: 'APPEARANCE & COLOR THEME', color: spec.textMuted),
              const SizedBox(height: 10),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 2.35,
                ),
                itemCount: InkMdThemes.all.length,
                itemBuilder: (_, idx) {
                  final option = InkMdThemes.all[idx];
                  final selected = option.id == _selectedTheme;
                  return Material(
                    color: spec.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                        color: selected ? spec.accent : spec.border,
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
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: option.background,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: option.border),
                              ),
                              child: Center(
                                child: Container(
                                  width: 12,
                                  height: 12,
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
                                      color: spec.heading,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    option.description,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: spec.textMuted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (selected) Icon(Icons.check_circle, color: spec.accent, size: 17),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: spec.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: spec.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Editor Font Size', style: TextStyle(color: spec.heading, fontWeight: FontWeight.w600, fontSize: 13)),
                        Text(
                          '${_fontSize.round()} px',
                          style: TextStyle(color: spec.accent, fontFamily: 'monospace', fontWeight: FontWeight.bold, fontSize: 12),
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
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _SectionTitle(label: 'OFFLINE STORAGE & CLOUD SYNC', color: spec.textMuted),
              const SizedBox(height: 10),
              Material(
                color: spec.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: spec.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(Icons.folder_outlined, color: spec.accent),
                      title: Text('Offline Notes Folder', style: TextStyle(color: spec.heading, fontSize: 13, fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        widget.workspacePath ?? 'Default local app vault (${widget.docCount} notes)',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: spec.textMuted, fontFamily: 'monospace', fontSize: 11),
                      ),
                      trailing: TextButton(
                        onPressed: widget.onChooseStorageFolder,
                        child: Text('Choose', style: TextStyle(color: spec.accent)),
                      ),
                    ),
                    Divider(height: 1, color: spec.border),
                    ListTile(
                      leading: Icon(Icons.cloud_outlined, color: spec.accent),
                      title: Text('Google Drive Sync', style: TextStyle(color: spec.heading, fontSize: 13, fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        widget.driveConnected
                            ? 'Connected${widget.driveEmail != null ? ' (${widget.driveEmail})' : ''}'
                            : 'Not connected · Optional least-privilege drive.file sync',
                        style: TextStyle(color: spec.textMuted, fontSize: 11),
                      ),
                      trailing: const Icon(Icons.chevron_right, size: 18),
                      onTap: () {
                        Navigator.pop(context);
                        widget.onOpenDriveSync();
                      },
                    ),
                    Divider(height: 1, color: spec.border),
                    ListTile(
                      leading: Icon(Icons.system_update_outlined, color: spec.accent),
                      title: Text('App Updates', style: TextStyle(color: spec.heading, fontSize: 13, fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        _formatUpdateSubtitle(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _updateResult?.hasUpdate == true ? spec.accent : spec.textMuted,
                          fontSize: 11,
                        ),
                      ),
                      trailing: _checkingUpdates
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: spec.accent),
                            )
                          : (_updateResult?.hasUpdate == true && widget.onOpenUpdateDialog != null
                              ? FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: spec.accent,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                  ),
                                  onPressed: () => widget.onOpenUpdateDialog!(_updateResult!),
                                  child: const Text('Update', style: TextStyle(fontSize: 12)),
                                )
                              : TextButton(
                                  onPressed: widget.onCheckUpdates != null ? _handleCheckUpdates : null,
                                  child: Text('Check Now', style: TextStyle(color: spec.accent)),
                                )),
                    ),
                    Divider(height: 1, color: spec.border),
                    ListTile(
                      leading: Icon(Icons.school_outlined, color: spec.accent),
                      title: Text('Welcome Tutorial', style: TextStyle(color: spec.heading, fontSize: 13, fontWeight: FontWeight.w600)),
                      subtitle: Text('Walk through offline workspace & sync features', style: TextStyle(color: spec.textMuted, fontSize: 11)),
                      trailing: const Icon(Icons.chevron_right, size: 18),
                      onTap: () {
                        Navigator.pop(context);
                        widget.onReplayTutorial();
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _SectionTitle(label: 'ABOUT INKMD', color: spec.textMuted),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: spec.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: spec.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: spec.border),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.asset('assets/images/inkmd_logo.png', width: 44, height: 44),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'InkMD v${InkAppInfo.version}',
                                style: TextStyle(color: spec.heading, fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              Text(
                                'Modern Markdown Editor · Local-First Vault',
                                style: TextStyle(color: spec.textSecondary, fontSize: 12),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Developed By Crystal Studio Labs',
                                style: TextStyle(color: spec.accent, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Local notes stay offline on your device inside your vault directory. Optional Google Drive sync uses strict drive.file permissions scoped exclusively to your InkMD/ folder.',
                      style: TextStyle(color: spec.textSecondary, fontSize: 12, height: 1.5),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _LinkChip(
                          label: 'Web App',
                          borderColor: spec.border,
                          textColor: spec.textPrimary,
                          onTap: () => _openUrl('https://ink-md.vercel.app/'),
                        ),
                        _LinkChip(
                          label: 'GitHub',
                          borderColor: spec.border,
                          textColor: spec.textPrimary,
                          onTap: () => _openUrl('https://github.com/Crystal-Studio-Labs/InkMD'),
                        ),
                        _LinkChip(
                          label: 'Releases',
                          borderColor: spec.border,
                          textColor: spec.textPrimary,
                          onTap: () => _openUrl(InkAppInfo.releasesPageUrl),
                        ),
                        _LinkChip(
                          label: 'PolyForm Noncommercial 1.0.0',
                          borderColor: spec.border,
                          textColor: spec.textPrimary,
                          onTap: () => _openUrl('https://github.com/Crystal-Studio-Labs/InkMD/blob/main/LICENSE'),
                        ),
                        _LinkChip(
                          label: 'Security Policy',
                          borderColor: spec.border,
                          textColor: spec.textPrimary,
                          onTap: () => _openUrl('https://github.com/Crystal-Studio-Labs/InkMD/blob/main/SECURITY.md'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String label;
  final Color color;

  const _SectionTitle({required this.label, required this.color});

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

class _LinkChip extends StatelessWidget {
  final String label;
  final Color borderColor;
  final Color textColor;
  final VoidCallback onTap;

  const _LinkChip({
    required this.label,
    required this.borderColor,
    required this.textColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: borderColor),
        ),
        child: Text(label, style: TextStyle(color: textColor, fontSize: 11, fontWeight: FontWeight.w500)),
      ),
    );
  }
}
