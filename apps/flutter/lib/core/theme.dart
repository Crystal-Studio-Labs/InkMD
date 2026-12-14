import 'package:flutter/material.dart';

enum InkColorTheme {
  paperLight,
  midnightDark,
  nordicSlate,
  sepiaWarm,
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
      id: InkColorTheme.sepiaWarm,
      key: 'sepia',
      label: 'Sepia Warm',
      description: 'Gentle eye-care warm paper',
      isDark: false,
      background: Color(0xFFFBF7F0),
      surface: Color(0xFFF5EFE4),
      hover: Color(0xFFEBE2D2),
      border: Color(0xFFDFD3BF),
      textPrimary: Color(0xFF3B2F24),
      textSecondary: Color(0xFF685643),
      textMuted: Color(0xFF8B7660),
      heading: Color(0xFF241B13),
      accent: Color(0xFFB45309),
      codeBackground: Color(0xFFEFE6D6),
    ),
  ];

  static InkThemeSpec specOf(InkColorTheme theme) {
    return all.firstWhere((t) => t.id == theme, orElse: () => all.first);
  }

  static InkColorTheme fromKey(String? key) {
    for (final spec in all) {
      if (spec.key == key) return spec.id;
    }
    return defaultTheme;
  }
}
