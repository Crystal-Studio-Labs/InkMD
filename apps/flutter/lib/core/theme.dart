import 'package:flutter/material.dart';

class InkMdThemes {
  static const accentDark = Color(0xFFF97316);
  static const accentLight = Color(0xFFEA580C);

  static final ThemeData retroDark = ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: const Color(0xFF121212),
    colorScheme: const ColorScheme.dark(
      primary: accentDark,
      surface: Color(0xFF1A1A1A),
      onSurface: Color(0xFFE5E5E5),
    ),
    dividerColor: const Color(0xFF333333),
  );

  static final ThemeData cleanLight = ThemeData(
    brightness: Brightness.light,
    scaffoldBackgroundColor: const Color(0xFFFAFAFA),
    colorScheme: const ColorScheme.light(
      primary: accentLight,
      surface: Color(0xFFFFFFFF),
      onSurface: Color(0xFF18181B),
    ),
    dividerColor: const Color(0xFFE4E4E7),
  );
}
