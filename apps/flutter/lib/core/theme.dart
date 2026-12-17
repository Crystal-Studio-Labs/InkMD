import 'package:flutter/material.dart';

enum InkColorTheme {
  paperLight,
  midnightDark,
  nordicSlate,
  obsidianAmoled,
  forestPine,
  tokyoDusk,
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
  });

  ThemeData toThemeData() {
    final brightness = isDark ? Brightness.dark : Brightness.light;
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: background,
      cardColor: surface,
      dividerColor: border,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: accent,
        onPrimary: Colors.white,
        secondary: accent,
        onSecondary: Colors.white,
        error: const Color(0xFFDC2626),
        onError: Colors.white,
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
      textMuted: Color(0xFF737373),
      heading: Color(0xFFFFFFFF),
      accent: Color(0xFFF97316),
      codeBackground: Color(0xFF262626),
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
      textMuted: Color(0xFF64748B),
      heading: Color(0xFFF8FAFC),
      accent: Color(0xFF38BDF8),
      codeBackground: Color(0xFF1E293B),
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
      textMuted: Color(0xFF71717A),
      heading: Color(0xFFFFFFFF),
      accent: Color(0xFFA855F7),
      codeBackground: Color(0xFF14141D),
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
      textMuted: Color(0xFF689483),
      heading: Color(0xFFF4FBF7),
      accent: Color(0xFF10B981),
      codeBackground: Color(0xFF152C23),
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
      textMuted: Color(0xFF6E7291),
      heading: Color(0xFFF8F9FF),
      accent: Color(0xFFF43F5E),
      codeBackground: Color(0xFF242433),
    ),
  ];

  static InkThemeSpec specOf(InkColorTheme theme) {
    return all.firstWhere((t) => t.id == theme, orElse: () => all.first);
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
