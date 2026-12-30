import 'package:flutter/material.dart';

import '../models/mux_settings.dart';

class MuxColors {
  static const Color bg = Color(0xFF15181E);
  static const Color surface = Color(0xFF1C2027);
  static const Color surfaceElevated = Color(0xFF252A33);
  static const Color outgoingBubble = Color(0xFF2D2A3E);
  static const Color border = Color(0xFF2E3440);
  static const Color textPrimary = Color(0xFFE6E9EF);
  static const Color textMuted = Color(0xFF8B949E);
  static const Color accent = Color(0xFFB8A2D4);
  static const Color success = Color(0xFF98C379);
  static const Color warning = Color(0xFFE5C07B);
  static const Color error = Color(0xFFE06C75);
}

ThemeData buildMuxTheme([MuxSettings? settings]) {
  final t = settings?.theme ?? MuxThemePreset.graphite;
  final accent = settings?.accent ?? MuxColors.accent;
  final font = settings?.font ?? MuxFontPreset.system;

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: font.family,
    scaffoldBackgroundColor: t.bg,
    colorScheme: ColorScheme.dark(
      primary: accent,
      onPrimary: t.bg,
      surface: t.surface,
      onSurface: t.textPrimary,
      error: MuxColors.error,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: t.surface,
      foregroundColor: t.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    dividerColor: t.border,
  );
}
