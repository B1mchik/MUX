import 'package:flutter/material.dart'; 

class MuxColors 
{
	// Backgrounds
	static const Color bg              = Color(0xFF15181E);	// chat background
	static const Color surface         = Color(0xFF1C2027);	// sidebar, appbar
	static const Color surfaceElevated = Color(0xFF252A33);	// input, incoming bubble, cards
	static const Color outgoingBubble  = Color(0xFF2D2A3E);	// outgoing bubble

	// Borders
	static const Color border          = Color(0xFF2E3440);	// dividers, field borders

	// Text
	static const Color textPrimary     = Color(0xFFE6E9EF);	// main text
	static const Color textMuted       = Color(0xFF8B949E);	// time, captions, placeholders

	// Semantic
	static const Color accent          = Color(0xFFB8A2D4);	// buttons, active chat, highlights
	static const Color success         = Color(0xFF98C379);	// online dot, E2EE badge
	static const Color warning         = Color(0xFFE5C07B);	// PLAINTEXT badge
	static const Color error           = Color(0xFFE06C75);	// connection / validation errors
}  

ThemeData buildMuxTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: MuxColors.bg,
    colorScheme: const ColorScheme.dark(
    primary: MuxColors.accent,
    onPrimary: MuxColors.bg, // темный текст поверх светлой лавандовой кнопки
    surface: MuxColors.surface,
    onSurface: MuxColors.textPrimary,
    error: MuxColors.error,
    ),
    dividerColor: MuxColors.border,
  );
}

