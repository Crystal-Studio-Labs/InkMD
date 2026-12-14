import 'package:flutter/material.dart';
import '../../core/theme.dart';

class WelcomeTutorialScreen extends StatefulWidget {
  final InkThemeSpec themeSpec;
  final String? workspacePath;
  final Future<String?> Function() onChooseStorageFolder;
  final VoidCallback onFinish;

  const WelcomeTutorialScreen({
    super.key,
    required this.themeSpec,
    required this.workspacePath,
    required this.onChooseStorageFolder,
    required this.onFinish,
  });

  @override
  State<WelcomeTutorialScreen> createState() => _WelcomeTutorialScreenState();
}

class _WelcomeTutorialScreenState extends State<WelcomeTutorialScreen> {
  final PageController _pageController = PageController();
  int _pageIndex = 0;
  String? _selectedFolder;
  bool _pickingFolder = false;

  @override
  void initState() {
    super.initState();
    _selectedFolder = widget.workspacePath;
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
      if (chosen != null) _selectedFolder = chosen;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.themeSpec;
    final pages = [
      (
        icon: Icons.edit_note_rounded,
        title: 'Modern Markdown Workspace',
        description:
            'Write cleanly with GFM tables, KaTeX math, multi-tab notes, slash commands, undo/redo, and 4 studio color themes.',
        isStorageStep: false,
      ),
      (
        icon: Icons.folder_copy_outlined,
        title: 'Offline Storage Access',
        description:
            'Your notes live locally on your device first. Optionally choose a local folder so your .md files stay directly accessible offline.',
        isStorageStep: true,
      ),
      (
        icon: Icons.cloud_sync_outlined,
        title: 'Optional Google Drive Sync',
        description:
            'Connect your Google Drive anytime from the top bar or Settings. InkMD uses least-privilege drive.file access for your InkMD/ folder only.',
        isStorageStep: false,
      ),
    ];

    final isLast = _pageIndex == pages.length - 1;

    return Scaffold(
      backgroundColor: t.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.asset('assets/images/inkmd_logo.png', width: 28, height: 28),
                      ),
                      const SizedBox(width: 8),
                      Text('INK', style: TextStyle(color: t.heading, fontWeight: FontWeight.w800)),
                      Text('MD', style: TextStyle(color: t.accent, fontWeight: FontWeight.w800)),
                    ],
                  ),
                  TextButton(
                    onPressed: widget.onFinish,
                    child: Text('Skip', style: TextStyle(color: t.textMuted)),
                  ),
                ],
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: pages.length,
                  onPageChanged: (idx) => setState(() => _pageIndex = idx),
                  itemBuilder: (_, idx) {
                    final item = pages[idx];
                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 72,
                              height: 72,
                              decoration: BoxDecoration(
                                color: t.surface,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: t.border),
                              ),
                              child: Icon(item.icon, size: 34, color: t.accent),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              item.title,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: t.heading,
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              item.description,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: t.textSecondary,
                                fontSize: 14,
                                height: 1.6,
                              ),
                            ),
                            if (item.isStorageStep) ...[
                              const SizedBox(height: 22),
                              OutlinedButton.icon(
                                onPressed: _pickingFolder ? null : _grantOfflineFolder,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: t.accent,
                                  side: BorderSide(color: t.border),
                                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                                ),
                                icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                                label: Text(
                                  _pickingFolder ? 'Selecting...' : 'Choose Offline Notes Folder',
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                              if (_selectedFolder != null) ...[
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: t.surface,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: t.border),
                                  ),
                                  child: Text(
                                    _selectedFolder!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: t.textMuted,
                                      fontFamily: 'monospace',
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  pages.length,
                  (i) => AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _pageIndex ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _pageIndex ? t.accent : t.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: 260,
                height: 46,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: t.accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    if (isLast) {
                      widget.onFinish();
                    } else {
                      _pageController.nextPage(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                      );
                    }
                  },
                  child: Text(
                    isLast ? 'Open InkMD' : 'Continue',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Developed By Crystal Studio Labs',
                style: TextStyle(
                  color: t.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
