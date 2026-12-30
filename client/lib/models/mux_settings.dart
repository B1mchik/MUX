import 'package:flutter/material.dart';

enum MuxThemePreset {
  graphite(
    label: 'Графит (Hyprland)',
    bg: Color(0xFF15181E),
    surface: Color(0xFF1C2027),
    surfaceElevated: Color(0xFF252A33),
    border: Color(0xFF2E3440),
    textPrimary: Color(0xFFE6E9EF),
    textMuted: Color(0xFF8B949E),
  ),
  oled(
    label: 'OLED Чёрный',
    bg: Color(0xFF000000),
    surface: Color(0xFF0B0C0E),
    surfaceElevated: Color(0xFF15171A),
    border: Color(0xFF23262B),
    textPrimary: Color(0xFFF3F4F6),
    textMuted: Color(0xFF8A8F98),
  ),
  midnight(
    label: 'Полночный синий',
    bg: Color(0xFF0E1621),
    surface: Color(0xFF17212B),
    surfaceElevated: Color(0xFF202B36),
    border: Color(0xFF2B3947),
    textPrimary: Color(0xFFE8EEF5),
    textMuted: Color(0xFF7D93A8),
  ),
  catppuccin(
    label: 'Catppuccin Mocha',
    bg: Color(0xFF11111B),
    surface: Color(0xFF181825),
    surfaceElevated: Color(0xFF242436),
    border: Color(0xFF313244),
    textPrimary: Color(0xFFCDD6F4),
    textMuted: Color(0xFF9399B2),
  ),
  tokyoNight(
    label: 'Tokyo Night',
    bg: Color(0xFF16161E),
    surface: Color(0xFF1A1B26),
    surfaceElevated: Color(0xFF24283B),
    border: Color(0xFF32374D),
    textPrimary: Color(0xFFC0CAF5),
    textMuted: Color(0xFF787C99),
  ),
  nord(
    label: 'Nord',
    bg: Color(0xFF242933),
    surface: Color(0xFF2E3440),
    surfaceElevated: Color(0xFF3B4252),
    border: Color(0xFF434C5E),
    textPrimary: Color(0xFFECEFF4),
    textMuted: Color(0xFF9AA5B8),
  ),
  dracula(
    label: 'Dracula',
    bg: Color(0xFF1E1F29),
    surface: Color(0xFF282A36),
    surfaceElevated: Color(0xFF343746),
    border: Color(0xFF44475A),
    textPrimary: Color(0xFFF8F8F2),
    textMuted: Color(0xFF9B9EC2),
  ),
  forest(
    label: 'Хвойный сланец',
    bg: Color(0xFF101815),
    surface: Color(0xFF16211D),
    surfaceElevated: Color(0xFF1F2D27),
    border: Color(0xFF2A3B34),
    textPrimary: Color(0xFFE4EFEA),
    textMuted: Color(0xFF849C92),
  ),
  espresso(
    label: 'Тёплый эспрессо',
    bg: Color(0xFF171312),
    surface: Color(0xFF211C1A),
    surfaceElevated: Color(0xFF2C2522),
    border: Color(0xFF3A312D),
    textPrimary: Color(0xFFF0E9E4),
    textMuted: Color(0xFF9F8F86),
  ),
  plum(
    label: 'Сливовый закат',
    bg: Color(0xFF16101B),
    surface: Color(0xFF201828),
    surfaceElevated: Color(0xFF2B2136),
    border: Color(0xFF3B2E4A),
    textPrimary: Color(0xFFF2ECF8),
    textMuted: Color(0xFFA092B0),
  );

  final String label;
  final Color bg;
  final Color surface;
  final Color surfaceElevated;
  final Color border;
  final Color textPrimary;
  final Color textMuted;

  const MuxThemePreset({
    required this.label,
    required this.bg,
    required this.surface,
    required this.surfaceElevated,
    required this.border,
    required this.textPrimary,
    required this.textMuted,
  });

  static MuxThemePreset byName(String? name) => MuxThemePreset.values.firstWhere(
        (e) => e.name == name,
        orElse: () => MuxThemePreset.graphite,
      );
}

enum MuxFontPreset {
  system(label: 'Системный', family: null),
  cleanSans(label: 'Clean Sans', family: 'sans-serif'),
  lightSans(
    label: 'Тонкий Light',
    family: 'sans-serif-light',
    weight: FontWeight.w300,
  ),
  mediumSans(
    label: 'Средний Medium',
    family: 'sans-serif-medium',
    weight: FontWeight.w500,
  ),
  condensed(
    label: 'Узкий Condensed',
    family: 'sans-serif-condensed',
    letterSpacing: -0.2,
  ),
  mono(label: 'Терминал Mono', family: 'monospace', letterSpacing: -0.2),
  serifMono(
    label: 'Машинопись',
    family: 'serif-monospace',
    letterSpacing: -0.1,
  ),
  serif(label: 'Классика Serif', family: 'serif'),
  casual(label: 'Живой Casual', family: 'casual'),
  cursive(label: 'Каллиграфия', family: 'cursive'),
  wide(
    label: 'Широкий Air',
    family: 'sans-serif',
    letterSpacing: 0.7,
    weight: FontWeight.w500,
  ),
  italicMono(
    label: 'Неон Italic',
    family: 'monospace',
    fontStyle: FontStyle.italic,
  );

  final String label;
  final String? family;
  final FontWeight? weight;
  final double? letterSpacing;
  final FontStyle? fontStyle;

  const MuxFontPreset({
    required this.label,
    required this.family,
    this.weight,
    this.letterSpacing,
    this.fontStyle,
  });

  TextStyle apply(TextStyle base, {bool preserveWeight = false}) {
    return base.copyWith(
      fontFamily: family ?? base.fontFamily,
      fontWeight: preserveWeight ? base.fontWeight : (weight ?? base.fontWeight),
      letterSpacing: letterSpacing ?? base.letterSpacing,
      fontStyle: fontStyle ?? base.fontStyle,
    );
  }

  static MuxFontPreset byName(String? name) => MuxFontPreset.values.firstWhere(
        (e) => e.name == name,
        orElse: () => MuxFontPreset.system,
      );
}

enum MuxChatPattern {
  none(label: 'Нет'),
  dots(label: 'Точки'),
  grid(label: 'Сетка'),
  glow(label: 'Свечение'),
  stripes(label: 'Штрихи'),
  stars(label: 'Звёзды'),
  waves(label: 'Волны'),
  doodle(label: 'Символы TG');

  final String label;
  const MuxChatPattern({required this.label});

  static MuxChatPattern byName(String? name) => MuxChatPattern.values.firstWhere(
        (e) => e.name == name,
        orElse: () => MuxChatPattern.dots,
      );
}

enum MuxBubbleStyle {
  classic(label: 'Классика'),
  gradient(label: 'Градиент'),
  outlined(label: 'Контур');

  final String label;
  const MuxBubbleStyle({required this.label});

  static MuxBubbleStyle byName(String? name) => MuxBubbleStyle.values.firstWhere(
        (e) => e.name == name,
        orElse: () => MuxBubbleStyle.classic,
      );
}

enum MuxNavStyle {
  pillLabeled(label: 'Пилюля с текстом'),
  pillCompact(label: 'Компактная пилюля');

  final String label;
  const MuxNavStyle({required this.label});

  static MuxNavStyle byName(String? name) => MuxNavStyle.values.firstWhere(
        (e) => e.name == name,
        orElse: () => MuxNavStyle.pillLabeled,
      );
}

class MuxSettings extends ChangeNotifier {
  static const List<Color> accentPalette = [
    Color(0xFFB8A2D4),
    Color(0xFF61AFEF),
    Color(0xFF38BDF8),
    Color(0xFF98C379),
    Color(0xFF34D399),
    Color(0xFFE5C07B),
    Color(0xFFFB923C),
    Color(0xFFE06C75),
    Color(0xFFF472B6),
    Color(0xFFEC4899),
    Color(0xFF56B6C2),
    Color(0xFF818CF8),
    Color(0xFFA78BFA),
    Color(0xFFCBA6F7),
    Color(0xFFF5E0DC),
    Color(0xFF94A3B8),
  ];

  MuxThemePreset _theme = MuxThemePreset.graphite;
  Color _accent = const Color(0xFF61AFEF);
  MuxFontPreset _font = MuxFontPreset.system;
  MuxChatPattern _pattern = MuxChatPattern.dots;
  MuxBubbleStyle _bubbleStyle = MuxBubbleStyle.classic;
  MuxNavStyle _navStyle = MuxNavStyle.pillLabeled;
  double _fontSize = 14.5;
  double _bubbleRadius = 16;
  double _circleSize = 210;
  bool _bubbleTail = true;
  bool _compactMode = false;
  bool _showCryptoBadge = true;
  bool _showAvatarsInChat = true;

  MuxThemePreset get theme => _theme;
  Color get accent => _accent;
  MuxFontPreset get font => _font;
  MuxChatPattern get pattern => _pattern;
  MuxBubbleStyle get bubbleStyle => _bubbleStyle;
  MuxNavStyle get navStyle => _navStyle;
  double get fontSize => _fontSize;
  double get bubbleRadius => _bubbleRadius;
  double get circleSize => _circleSize;
  bool get bubbleTail => _bubbleTail;
  bool get compactMode => _compactMode;
  bool get showCryptoBadge => _showCryptoBadge;
  bool get showAvatarsInChat => _showAvatarsInChat;

  Color get outgoingBubble =>
      Color.lerp(_theme.surfaceElevated, _accent, 0.24)!;

  set theme(MuxThemePreset v) {
    if (_theme == v) return;
    _theme = v;
    notifyListeners();
  }

  set accent(Color v) {
    if (_accent == v) return;
    _accent = v;
    notifyListeners();
  }

  set font(MuxFontPreset v) {
    if (_font == v) return;
    _font = v;
    notifyListeners();
  }

  set pattern(MuxChatPattern v) {
    if (_pattern == v) return;
    _pattern = v;
    notifyListeners();
  }

  set bubbleStyle(MuxBubbleStyle v) {
    if (_bubbleStyle == v) return;
    _bubbleStyle = v;
    notifyListeners();
  }

  set navStyle(MuxNavStyle v) {
    if (_navStyle == v) return;
    _navStyle = v;
    notifyListeners();
  }

  set fontSize(double v) {
    final clamped = v.clamp(12.0, 19.0);
    if (_fontSize == clamped) return;
    _fontSize = clamped;
    notifyListeners();
  }

  set bubbleRadius(double v) {
    final clamped = v.clamp(4.0, 24.0);
    if (_bubbleRadius == clamped) return;
    _bubbleRadius = clamped;
    notifyListeners();
  }

  set circleSize(double v) {
    final clamped = v.clamp(170.0, 250.0);
    if (_circleSize == clamped) return;
    _circleSize = clamped;
    notifyListeners();
  }

  set bubbleTail(bool v) {
    if (_bubbleTail == v) return;
    _bubbleTail = v;
    notifyListeners();
  }

  set compactMode(bool v) {
    if (_compactMode == v) return;
    _compactMode = v;
    notifyListeners();
  }

  set showCryptoBadge(bool v) {
    if (_showCryptoBadge == v) return;
    _showCryptoBadge = v;
    notifyListeners();
  }

  set showAvatarsInChat(bool v) {
    if (_showAvatarsInChat == v) return;
    _showAvatarsInChat = v;
    notifyListeners();
  }

  Map<String, dynamic> toJson() => {
        'theme': _theme.name,
        'accent': _accent.toARGB32(),
        'font': _font.name,
        'pattern': _pattern.name,
        'bubbleStyle': _bubbleStyle.name,
        'navStyle': _navStyle.name,
        'fontSize': _fontSize,
        'bubbleRadius': _bubbleRadius,
        'circleSize': _circleSize,
        'bubbleTail': _bubbleTail,
        'compactMode': _compactMode,
        'showCryptoBadge': _showCryptoBadge,
        'showAvatarsInChat': _showAvatarsInChat,
      };

  void loadFromJson(Map<String, dynamic> json) {
    _theme = MuxThemePreset.byName(json['theme'] as String?);
    final accVal = json['accent'];
    if (accVal is int) _accent = Color(accVal);
    _font = MuxFontPreset.byName(json['font'] as String?);
    _pattern = MuxChatPattern.byName(json['pattern'] as String?);
    _bubbleStyle = MuxBubbleStyle.byName(json['bubbleStyle'] as String?);
    _navStyle = MuxNavStyle.byName(json['navStyle'] as String?);
    final fs = json['fontSize'];
    if (fs is num) _fontSize = fs.toDouble().clamp(12.0, 19.0);
    final br = json['bubbleRadius'];
    if (br is num) _bubbleRadius = br.toDouble().clamp(4.0, 24.0);
    final cs = json['circleSize'];
    if (cs is num) _circleSize = cs.toDouble().clamp(170.0, 250.0);
    if (json['bubbleTail'] is bool) _bubbleTail = json['bubbleTail'] as bool;
    if (json['compactMode'] is bool) _compactMode = json['compactMode'] as bool;
    if (json['showCryptoBadge'] is bool) {
      _showCryptoBadge = json['showCryptoBadge'] as bool;
    }
    if (json['showAvatarsInChat'] is bool) {
      _showAvatarsInChat = json['showAvatarsInChat'] as bool;
    }
    notifyListeners();
  }
}
