import 'package:flutter/material.dart';

class _OnboardingSlide {
  final IconData icon;
  final String title;
  final String subtitle;
  final String tip;

  const _OnboardingSlide({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.tip,
  });
}

const _slides = <_OnboardingSlide>[
  _OnboardingSlide(
    icon: Icons.edit_note_rounded,
    title: 'Write Without Friction',
    subtitle:
        'Enjoy a distraction-free Modern Retro workspace with Retro Dark & Clean Light themes, multi-tab notes, and quick slash commands.',
    tip: 'Tap the ⚡ Slash button or toolbar icons to insert blocks in one tap.',
  ),
  _OnboardingSlide(
    icon: Icons.functions_rounded,
    title: 'Full Markdown & LaTeX Math',
    subtitle:
        'Render GitHub-Flavored tables, interactive task checklists, syntax-highlighted code blocks, and KaTeX equations side by side.',
    tip: 'Wrap equations in \$...\$ or \$\$...\$\$ for instant math rendering.',
  ),
  _OnboardingSlide(
    icon: Icons.folder_special_rounded,
    title: 'Local-First Vault',
    subtitle:
        'Every keystroke is saved locally first so you can write completely offline and open or export .md files anytime.',
    tip: 'Open the left Drawer to manage notes or import .md files from disk.',
  ),
  _OnboardingSlide(
    icon: Icons.cloud_done_rounded,
    title: 'Private Google Drive Sync',
    subtitle:
        'Optionally connect Google Drive using least-privilege drive.file permissions—InkMD only touches its own InkMD/ folder.',
    tip: 'Edited on two devices offline? Conflict copies preserve both drafts safely.',
  ),
];

class WelcomeTutorialScreen extends StatefulWidget {
  final VoidCallback onFinish;

  const WelcomeTutorialScreen({super.key, required this.onFinish});

  @override
  State<WelcomeTutorialScreen> createState() => _WelcomeTutorialScreenState();
}

class _WelcomeTutorialScreenState extends State<WelcomeTutorialScreen> {
  final PageController _pageController = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _index == _slides.length - 1;
    const accent = Color(0xFFF97316);

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.asset(
                              'assets/images/inkmd_logo.png',
                              width: 28,
                              height: 28,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'INKMD',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ],
                      ),
                      TextButton(
                        onPressed: widget.onFinish,
                        child: const Text(
                          'Skip',
                          style: TextStyle(color: Color(0xFFA3A3A3)),
                        ),
                      ),
                    ],
                  ),
                  Expanded(
                    child: PageView.builder(
                      controller: _pageController,
                      itemCount: _slides.length,
                      onPageChanged: (i) => setState(() => _index = i),
                      itemBuilder: (_, i) {
                        final slide = _slides[i];
                        return Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 88,
                              height: 88,
                              decoration: BoxDecoration(
                                color: accent.withAlpha(28),
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(color: accent.withAlpha(110)),
                              ),
                              child: Icon(slide.icon, size: 42, color: accent),
                            ),
                            const SizedBox(height: 28),
                            Text(
                              slide.title,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              slide.subtitle,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 15,
                                height: 1.6,
                                color: Color(0xFFD4D4D4),
                              ),
                            ),
                            const SizedBox(height: 20),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1A1A1A),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFF333333)),
                              ),
                              child: Text(
                                slide.tip,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12,
                                  color: Color(0xFFFB923C),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < _slides.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: i == _index ? 22 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: i == _index ? accent : const Color(0xFF333333),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () {
                        if (isLast) {
                          widget.onFinish();
                        } else {
                          _pageController.nextPage(
                            duration: const Duration(milliseconds: 260),
                            curve: Curves.easeOut,
                          );
                        }
                      },
                      child: Text(
                        isLast ? 'Start Writing' : 'Next',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Crystal Studio Labs',
                    style: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF737373),
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
