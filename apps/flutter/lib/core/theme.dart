import 'package:flutter/material.dart';

enum InkColorTheme {
  paperLight,
  warmCream,
  solarizedLight,
  nordLight,
  midnightDark,
  nordicSlate,
  obsidianAmoled,
  forestPine,
  tokyoDusk,
}

enum InkThemeMode {
  paper,
  cream,
  solarizedLight,
  nordLight,
  midnight,
  nordic,
  obsidian,
  forest,
  tokyo,
  system,
}

class InkCalloutPalette {
  final Color note;
  final Color tip;
  final Color important;
  final Color warning;
  final Color caution;

  const InkCalloutPalette({
    required this.note,
    required this.tip,
    required this.important,
    required this.warning,
    required this.caution,
  });

  Color colorFor(String type) {
    return switch (type.toLowerCase()) {
      'tip' => tip,
      'important' => important,
      'warning' => warning,
      'caution' => caution,
      _ => note,
    };
  }
}

class InkCodeBlockPalette {
  final Color surface;
  final Color headerSurface;
  final Color border;
  final Color text;
  final Color muted;
  final String syntaxThemeKey;

  const InkCodeBlockPalette({
    required this.surface,
    required this.headerSurface,
    required this.border,
    required this.text,
    required this.muted,
    required this.syntaxThemeKey,
  });
}

class InkMermaidPalette {
  final Color background;
  final Color border;
  final Color nodeFill;
  final Color nodeStroke;
  final Color nodeText;
  final Color edgeColor;
  final Color labelBackground;
  final Color labelText;
  final Color lifelineColor;
  final Color noteFill;
  final Color noteStroke;

  const InkMermaidPalette({
    required this.background,
    required this.border,
    required this.nodeFill,
    required this.nodeStroke,
    required this.nodeText,
    required this.edgeColor,
    required this.labelBackground,
    required this.labelText,
    required this.lifelineColor,
    required this.noteFill,
    required this.noteStroke,
  });
}

class InkThemeSpec {
  final InkColorTheme id;
  final String key;
  final String label;
  final String description;
  final bool isDark;
  final Color background;
  final Color surface;
  final Color hover;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color heading;
  final Color accent;
  final Color codeBackground;
  final Color highlightBackground;
  final Color frontmatterBackground;
  final Color frontmatterChipBackground;
  final Color frontmatterChipBorder;
  final InkCalloutPalette callouts;
  final InkCodeBlockPalette codeBlock;
  final InkMermaidPalette mermaid;

  const InkThemeSpec({
    required this.id,
    required this.key,
    required this.label,
    required this.description,
    required this.isDark,
    required this.background,
    required this.surface,
    required this.hover,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.heading,
    required this.accent,
    required this.codeBackground,
    required this.highlightBackground,
    required this.frontmatterBackground,
    required this.frontmatterChipBackground,
    required this.frontmatterChipBorder,
    required this.callouts,
    required this.codeBlock,
    required this.mermaid,
  });

  ThemeData toThemeData() {
    final brightness = isDark ? Brightness.dark : Brightness.light;
    final onPrimary = accent.computeLuminance() > 0.45
        ? const Color(0xFF0F172A)
        : Colors.white;
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: background,
      cardColor: surface,
      dividerColor: border,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: accent,
        onPrimary: onPrimary,
        secondary: accent,
        onSecondary: onPrimary,
        error: isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626),
        onError: isDark ? const Color(0xFF1A0505) : Colors.white,
        surface: surface,
        onSurface: textPrimary,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: heading,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: border),
        ),
      ),
    );
  }
}

class InkMdThemes {
  static const InkColorTheme defaultTheme = InkColorTheme.paperLight;
  static const InkColorTheme defaultDarkTheme = InkColorTheme.midnightDark;

  static const InkCalloutPalette _lightCallouts = InkCalloutPalette(
    note: Color(0xFF2563EB),
    tip: Color(0xFF059669),
    important: Color(0xFF7C3AED),
    warning: Color(0xFFD97706),
    caution: Color(0xFFDC2626),
  );

  static const InkCalloutPalette _darkCallouts = InkCalloutPalette(
    note: Color(0xFF60A5FA),
    tip: Color(0xFF34D399),
    important: Color(0xFFA78BFA),
    warning: Color(0xFFFBBF24),
    caution: Color(0xFFF87171),
  );

  static const List<InkThemeSpec> all = [
    InkThemeSpec(
      id: InkColorTheme.paperLight,
      key: 'paper',
      label: 'Paper Light',
      description: 'Crisp white studio workspace',
      isDark: false,
      background: Color(0xFFFFFFFF),
      surface: Color(0xFFF8FAFC),
      hover: Color(0xFFF1F5F9),
      border: Color(0xFFE2E8F0),
      textPrimary: Color(0xFF1E293B),
      textSecondary: Color(0xFF475569),
      textMuted: Color(0xFF64748B),
      heading: Color(0xFF0F172A),
      accent: Color(0xFFEA580C),
      codeBackground: Color(0xFFF1F5F9),
      highlightBackground: Color(0xFFFEF08A),
      frontmatterBackground: Color(0xFFF8FAFC),
      frontmatterChipBackground: Color(0xFFFFFFFF),
      frontmatterChipBorder: Color(0xFFE2E8F0),
      callouts: _lightCallouts,
      codeBlock: InkCodeBlockPalette(
        surface: Color(0xFFF8FAFC),
        headerSurface: Color(0xFFF1F5F9),
        border: Color(0xFFE2E8F0),
        text: Color(0xFF1E293B),
        muted: Color(0xFF64748B),
        syntaxThemeKey: 'atom-one-light',
      ),
      mermaid: InkMermaidPalette(
        background: Color(0xFFF8FAFC),
        border: Color(0xFFE2E8F0),
        nodeFill: Color(0xFFFFFFFF),
        nodeStroke: Color(0xFF94A3B8),
        nodeText: Color(0xFF0F172A),
        edgeColor: Color(0xFF475569),
        labelBackground: Color(0xFFFFFFFF),
        labelText: Color(0xFF334155),
        lifelineColor: Color(0xFFCBD5E1),
        noteFill: Color(0xFFFEF3C7),
        noteStroke: Color(0xFFF59E0B),
      ),
    ),
    InkThemeSpec(
      id: InkColorTheme.warmCream,
      key: 'cream',
      label: 'Warm Cream',
      description: 'Soft editorial paper with amber ink',
      isDark: false,
      background: Color(0xFFFAF6EE),
      surface: Color(0xFFF3ECE0),
      hover: Color(0xFFEAE0D0),
      border: Color(0xFFDDD2C0),
      textPrimary: Color(0xFF2C241B),
      textSecondary: Color(0xFF574A3A),
      textMuted: Color(0xFF6F604D),
      heading: Color(0xFF1A140E),
      accent: Color(0xFFB45309),
      codeBackground: Color(0xFFEEE6D8),
      highlightBackground: Color(0xFFFDE68A),
      frontmatterBackground: Color(0xFFF3ECE0),
      frontmatterChipBackground: Color(0xFFFAF6EE),
      frontmatterChipBorder: Color(0xFFDDD2C0),
      callouts: InkCalloutPalette(
        note: Color(0xFF1D4ED8),
        tip: Color(0xFF047857),
        important: Color(0xFF6D28D9),
        warning: Color(0xFFB45309),
        caution: Color(0xFFB91C1C),
      ),
      codeBlock: InkCodeBlockPalette(
        surface: Color(0xFFF5EFE3),
        headerSurface: Color(0xFFECE3D3),
        border: Color(0xFFDDD2C0),
        text: Color(0xFF2C241B),
        muted: Color(0xFF6F604D),
        syntaxThemeKey: 'github',
      ),
      mermaid: InkMermaidPalette(
        background: Color(0xFFF5EFE3),
        border: Color(0xFFDDD2C0),
        nodeFill: Color(0xFFFAF6EE),
        nodeStroke: Color(0xFFA89984),
        nodeText: Color(0xFF1A140E),
        edgeColor: Color(0xFF574A3A),
        labelBackground: Color(0xFFFAF6EE),
        labelText: Color(0xFF2C241B),
        lifelineColor: Color(0xFFD2C5B1),
        noteFill: Color(0xFFFEF3C7),
        noteStroke: Color(0xFFD97706),
      ),
    ),
    InkThemeSpec(
      id: InkColorTheme.solarizedLight,
      key: 'solarized-light',
      label: 'Solarized Light',
      description: 'Balanced warm parchment with cyan-blue',
      isDark: false,
      background: Color(0xFFFDF6E3),
      surface: Color(0xFFEEE8D5),
      hover: Color(0xFFE5DEC8),
      border: Color(0xFFD6CEB8),
      textPrimary: Color(0xFF3E4F54),
      textSecondary: Color(0xFF586E75),
      textMuted: Color(0xFF657B83),
      heading: Color(0xFF073642),
      accent: Color(0xFF268BD2),
      codeBackground: Color(0xFFEEE8D5),
      highlightBackground: Color(0xFFF3E29A),
      frontmatterBackground: Color(0xFFEEE8D5),
      frontmatterChipBackground: Color(0xFFFDF6E3),
      frontmatterChipBorder: Color(0xFFD6CEB8),
      callouts: InkCalloutPalette(
        note: Color(0xFF268BD2),
        tip: Color(0xFF2AA198),
        important: Color(0xFF6C71C4),
        warning: Color(0xFFB58900),
        caution: Color(0xFFDC322F),
      ),
      codeBlock: InkCodeBlockPalette(
        surface: Color(0xFFF4EEDB),
        headerSurface: Color(0xFFEEE8D5),
        border: Color(0xFFD6CEB8),
        text: Color(0xFF3E4F54),
        muted: Color(0xFF586E75),
        syntaxThemeKey: 'base16-solarized-light',
      ),
      mermaid: InkMermaidPalette(
        background: Color(0xFFF4EEDB),
        border: Color(0xFFD6CEB8),
        nodeFill: Color(0xFFFDF6E3),
        nodeStroke: Color(0xFF93A1A1),
        nodeText: Color(0xFF073642),
        edgeColor: Color(0xFF586E75),
        labelBackground: Color(0xFFFDF6E3),
        labelText: Color(0xFF3E4F54),
        lifelineColor: Color(0xFFCFC7B0),
        noteFill: Color(0xFFEEE8D5),
        noteStroke: Color(0xFFB58900),
      ),
    ),
    InkThemeSpec(
      id: InkColorTheme.nordLight,
      key: 'nord-light',
      label: 'Nord Light',
      description: 'Frosty arctic snow with steel blue',
      isDark: false,
      background: Color(0xFFECEFF4),
      surface: Color(0xFFE5E9F0),
      hover: Color(0xFFD8DEE9),
      border: Color(0xFFCFD6E3),
      textPrimary: Color(0xFF2E3440),
      textSecondary: Color(0xFF434C5E),
      textMuted: Color(0xFF4C566A),
      heading: Color(0xFF1F242D),
      accent: Color(0xFF5E81AC),
      codeBackground: Color(0xFFE2E7F0),
      highlightBackground: Color(0xFFEBCB8B),
      frontmatterBackground: Color(0xFFE5E9F0),
      frontmatterChipBackground: Color(0xFFF5F7FA),
      frontmatterChipBorder: Color(0xFFCFD6E3),
      callouts: InkCalloutPalette(
        note: Color(0xFF5E81AC),
        tip: Color(0xFF4D8A57),
        important: Color(0xFF8E6396),
        warning: Color(0xFFA66F29),
        caution: Color(0xFFBF616A),
      ),
      codeBlock: InkCodeBlockPalette(
        surface: Color(0xFFE5E9F0),
        headerSurface: Color(0xFFD8DEE9),
        border: Color(0xFFCFD6E3),
        text: Color(0xFF2E3440),
        muted: Color(0xFF4C566A),
        syntaxThemeKey: 'github',
      ),
      mermaid: InkMermaidPalette(
        background: Color(0xFFE5E9F0),
        border: Color(0xFFCFD6E3),
        nodeFill: Color(0xFFF5F7FA),
        nodeStroke: Color(0xFF81A1C1),
        nodeText: Color(0xFF2E3440),
        edgeColor: Color(0xFF4C566A),
        labelBackground: Color(0xFFECEFF4),
        labelText: Color(0xFF2E3440),
        lifelineColor: Color(0xFFC0C9D9),
        noteFill: Color(0xFFF3E5C8),
        noteStroke: Color(0xFFD08770),
      ),
    ),
    InkThemeSpec(
      id: InkColorTheme.midnightDark,
      key: 'midnight',
      label: 'Midnight Dark',
      description: 'High-contrast charcoal dark',
      isDark: true,
      background: Color(0xFF121212),
      surface: Color(0xFF1A1A1A),
      hover: Color(0xFF262626),
      border: Color(0xFF333333),
      textPrimary: Color(0xFFE5E5E5),
      textSecondary: Color(0xFFA3A3A3),
      textMuted: Color(0xFF8A8A8A),
      heading: Color(0xFFFFFFFF),
      accent: Color(0xFFF97316),
      codeBackground: Color(0xFF262626),
      highlightBackground: Color(0xFF5C4212),
      frontmatterBackground: Color(0xFF1A1A1A),
      frontmatterChipBackground: Color(0xFF242424),
      frontmatterChipBorder: Color(0xFF383838),
      callouts: _darkCallouts,
      codeBlock: InkCodeBlockPalette(
        surface: Color(0xFF181818),
        headerSurface: Color(0xFF222222),
        border: Color(0xFF333333),
        text: Color(0xFFE5E5E5),
        muted: Color(0xFFA3A3A3),
        syntaxThemeKey: 'atom-one-dark',
      ),
      mermaid: InkMermaidPalette(
        background: Color(0xFF181818),
        border: Color(0xFF333333),
        nodeFill: Color(0xFF222222),
        nodeStroke: Color(0xFF525252),
        nodeText: Color(0xFFF5F5F5),
        edgeColor: Color(0xFFA3A3A3),
        labelBackground: Color(0xFF181818),
        labelText: Color(0xFFE5E5E5),
        lifelineColor: Color(0xFF3A3A3A),
        noteFill: Color(0xFF3A2D14),
        noteStroke: Color(0xFFF59E0B),
      ),
    ),
    InkThemeSpec(
      id: InkColorTheme.nordicSlate,
      key: 'nordic',
      label: 'Nordic Slate',
      description: 'Cool slate blue ink',
      isDark: true,
      background: Color(0xFF0F172A),
      surface: Color(0xFF1E293B),
      hover: Color(0xFF334155),
      border: Color(0xFF334155),
      textPrimary: Color(0xFFE2E8F0),
      textSecondary: Color(0xFF94A3B8),
      textMuted: Color(0xFF7C8DA3),
      heading: Color(0xFFF8FAFC),
      accent: Color(0xFF38BDF8),
      codeBackground: Color(0xFF1E293B),
      highlightBackground: Color(0xFF423D1B),
      frontmatterBackground: Color(0xFF162032),
      frontmatterChipBackground: Color(0xFF1E293B),
      frontmatterChipBorder: Color(0xFF334155),
      callouts: _darkCallouts,
      codeBlock: InkCodeBlockPalette(
        surface: Color(0xFF131C2E),
        headerSurface: Color(0xFF1E293B),
        border: Color(0xFF334155),
        text: Color(0xFFE2E8F0),
        muted: Color(0xFF94A3B8),
        syntaxThemeKey: 'nord',
      ),
      mermaid: InkMermaidPalette(
        background: Color(0xFF131C2E),
        border: Color(0xFF334155),
        nodeFill: Color(0xFF1E293B),
        nodeStroke: Color(0xFF475569),
        nodeText: Color(0xFFF8FAFC),
        edgeColor: Color(0xFF94A3B8),
        labelBackground: Color(0xFF131C2E),
        labelText: Color(0xFFE2E8F0),
        lifelineColor: Color(0xFF334155),
        noteFill: Color(0xFF2D2B1B),
        noteStroke: Color(0xFFFBBF24),
      ),
    ),
    InkThemeSpec(
      id: InkColorTheme.obsidianAmoled,
      key: 'obsidian',
      label: 'Obsidian AMOLED',
      description: 'Pure black with electric violet',
      isDark: true,
      background: Color(0xFF000000),
      surface: Color(0xFF0B0B10),
      hover: Color(0xFF161622),
      border: Color(0xFF272736),
      textPrimary: Color(0xFFF4F4F5),
      textSecondary: Color(0xFFA1A1AA),
      textMuted: Color(0xFF83838E),
      heading: Color(0xFFFFFFFF),
      accent: Color(0xFFA855F7),
      codeBackground: Color(0xFF14141D),
      highlightBackground: Color(0xFF3B2452),
      frontmatterBackground: Color(0xFF0B0B10),
      frontmatterChipBackground: Color(0xFF14141D),
      frontmatterChipBorder: Color(0xFF272736),
      callouts: _darkCallouts,
      codeBlock: InkCodeBlockPalette(
        surface: Color(0xFF09090E),
        headerSurface: Color(0xFF14141D),
        border: Color(0xFF272736),
        text: Color(0xFFF4F4F5),
        muted: Color(0xFFA1A1AA),
        syntaxThemeKey: 'github-dark',
      ),
      mermaid: InkMermaidPalette(
        background: Color(0xFF09090E),
        border: Color(0xFF272736),
        nodeFill: Color(0xFF14141D),
        nodeStroke: Color(0xFF52526B),
        nodeText: Color(0xFFFFFFFF),
        edgeColor: Color(0xFFA1A1AA),
        labelBackground: Color(0xFF09090E),
        labelText: Color(0xFFF4F4F5),
        lifelineColor: Color(0xFF2A2A3B),
        noteFill: Color(0xFF281D3A),
        noteStroke: Color(0xFFA855F7),
      ),
    ),
    InkThemeSpec(
      id: InkColorTheme.forestPine,
      key: 'forest',
      label: 'Forest Pine',
      description: 'Deep evergreen emerald dark',
      isDark: true,
      background: Color(0xFF0B1914),
      surface: Color(0xFF11241D),
      hover: Color(0xFF183329),
      border: Color(0xFF214235),
      textPrimary: Color(0xFFE6F4EE),
      textSecondary: Color(0xFF9AC2B3),
      textMuted: Color(0xFF7FA899),
      heading: Color(0xFFF4FBF7),
      accent: Color(0xFF10B981),
      codeBackground: Color(0xFF152C23),
      highlightBackground: Color(0xFF2E492A),
      frontmatterBackground: Color(0xFF11241D),
      frontmatterChipBackground: Color(0xFF183329),
      frontmatterChipBorder: Color(0xFF274D3E),
      callouts: _darkCallouts,
      codeBlock: InkCodeBlockPalette(
        surface: Color(0xFF0E2019),
        headerSurface: Color(0xFF152C23),
        border: Color(0xFF214235),
        text: Color(0xFFE6F4EE),
        muted: Color(0xFF9AC2B3),
        syntaxThemeKey: 'github-dark-dimmed',
      ),
      mermaid: InkMermaidPalette(
        background: Color(0xFF0E2019),
        border: Color(0xFF214235),
        nodeFill: Color(0xFF163026),
        nodeStroke: Color(0xFF39705A),
        nodeText: Color(0xFFF4FBF7),
        edgeColor: Color(0xFF9AC2B3),
        labelBackground: Color(0xFF0E2019),
        labelText: Color(0xFFE6F4EE),
        lifelineColor: Color(0xFF244A3B),
        noteFill: Color(0xFF1F3828),
        noteStroke: Color(0xFF34D399),
      ),
    ),
    InkThemeSpec(
      id: InkColorTheme.tokyoDusk,
      key: 'tokyo',
      label: 'Tokyo Dusk',
      description: 'Indigo twilight with rose ink',
      isDark: true,
      background: Color(0xFF16161E),
      surface: Color(0xFF1F1F2B),
      hover: Color(0xFF2A2A3B),
      border: Color(0xFF34344A),
      textPrimary: Color(0xFFE2E4F3),
      textSecondary: Color(0xFFA0A4C0),
      textMuted: Color(0xFF888CA8),
      heading: Color(0xFFF8F9FF),
      accent: Color(0xFFF43F5E),
      codeBackground: Color(0xFF242433),
      highlightBackground: Color(0xFF45364D),
      frontmatterBackground: Color(0xFF1F1F2B),
      frontmatterChipBackground: Color(0xFF262636),
      frontmatterChipBorder: Color(0xFF3A3A52),
      callouts: _darkCallouts,
      codeBlock: InkCodeBlockPalette(
        surface: Color(0xFF1A1A26),
        headerSurface: Color(0xFF242433),
        border: Color(0xFF34344A),
        text: Color(0xFFE2E4F3),
        muted: Color(0xFFA0A4C0),
        syntaxThemeKey: 'tokyo-night-dark',
      ),
      mermaid: InkMermaidPalette(
        background: Color(0xFF1A1A26),
        border: Color(0xFF34344A),
        nodeFill: Color(0xFF242433),
        nodeStroke: Color(0xFF565678),
        nodeText: Color(0xFFF8F9FF),
        edgeColor: Color(0xFFA0A4C0),
        labelBackground: Color(0xFF1A1A26),
        labelText: Color(0xFFE2E4F3),
        lifelineColor: Color(0xFF3A3A52),
        noteFill: Color(0xFF332638),
        noteStroke: Color(0xFFF43F5E),
      ),
    ),
  ];

  static List<InkThemeSpec> get lightThemes =>
      all.where((t) => !t.isDark).toList(growable: false);

  static List<InkThemeSpec> get darkThemes =>
      all.where((t) => t.isDark).toList(growable: false);

  static InkThemeSpec specOf(InkColorTheme theme) {
    return all.firstWhere((t) => t.id == theme, orElse: () => all.first);
  }

  /// Resolves the effective [InkColorTheme] given the user's preferred theme,
  /// whether [followSystem] is enabled, and the active [platformBrightness].
  static InkColorTheme resolveTheme(
    InkColorTheme theme,
    bool followSystem,
    Brightness platformBrightness,
  ) {
    if (!followSystem) return theme;
    final spec = specOf(theme);
    final wantsDark = platformBrightness == Brightness.dark;
    if (spec.isDark == wantsDark) return theme;
    return wantsDark ? defaultDarkTheme : defaultTheme;
  }

  /// Infers the closest [InkThemeSpec] from a Flutter [ThemeData] (useful when
  /// [InkMarkdownPreview] is mounted without passing an explicit [themeSpec]).
  static InkThemeSpec inferFromThemeData(ThemeData themeData) {
    final bg = themeData.scaffoldBackgroundColor;
    for (final spec in all) {
      if (spec.background == bg) return spec;
    }
    final isDark = themeData.brightness == Brightness.dark;
    return specOf(isDark ? defaultDarkTheme : defaultTheme);
  }

  static InkColorTheme fromKey(String? key) {
    final normalized = key?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty || normalized == 'sepia') {
      return defaultTheme;
    }
    for (final spec in all) {
      if (spec.key == normalized) return spec.id;
    }
    return defaultTheme;
  }
}
