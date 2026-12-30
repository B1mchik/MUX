import 'package:flutter/material.dart';

import '../models/mux_settings.dart';
import '../widgets/chat_pattern_background.dart';

class SettingsScreen extends StatelessWidget {
  final MuxSettings settings;
  final bool showBackButton;
  final VoidCallback? onChanged;

  const SettingsScreen({
    super.key,
    required this.settings,
    this.showBackButton = true,
    this.onChanged,
  });

  void _touch(VoidCallback fn) {
    fn();
    onChanged?.call();
  }

  Widget _sectionTitle(String text, Color muted) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
        child: Text(
          text.toUpperCase(),
          style: TextStyle(
            color: muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.7,
          ),
        ),
      );

  Widget _card(MuxSettings s, Widget child) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: s.theme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: s.theme.border),
        ),
        child: child,
      );

  Widget _previewBubble({
    required MuxSettings s,
    required String text,
    required bool isMe,
    required String time,
  }) {
    final r = s.bubbleRadius;
    final tail = s.bubbleTail ? (r * 0.25).clamp(2.0, 6.0) : r;
    final radius = BorderRadius.only(
      topLeft: Radius.circular(r),
      topRight: Radius.circular(r),
      bottomLeft: Radius.circular(isMe ? r : tail),
      bottomRight: Radius.circular(isMe ? tail : r),
    );

    final decoration = switch (s.bubbleStyle) {
      MuxBubbleStyle.classic => BoxDecoration(
          color: isMe ? s.outgoingBubble : s.theme.surfaceElevated,
          borderRadius: radius,
          border: Border.all(
            color: isMe ? s.accent.withValues(alpha: 0.35) : s.theme.border,
          ),
        ),
      MuxBubbleStyle.gradient => BoxDecoration(
          gradient: isMe
              ? LinearGradient(
                  colors: [
                    Color.lerp(s.theme.surfaceElevated, s.accent, 0.34)!,
                    Color.lerp(s.theme.surface, s.accent, 0.16)!,
                  ],
                )
              : LinearGradient(
                  colors: [s.theme.surfaceElevated, s.theme.surface],
                ),
          borderRadius: radius,
          border: Border.all(
            color: isMe ? s.accent.withValues(alpha: 0.42) : s.theme.border,
          ),
        ),
      MuxBubbleStyle.outlined => BoxDecoration(
          color: (isMe ? s.accent : s.theme.surfaceElevated)
              .withValues(alpha: 0.08),
          borderRadius: radius,
          border: Border.all(
            color: isMe ? s.accent.withValues(alpha: 0.65) : s.theme.border,
          ),
        ),
    };

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.symmetric(vertical: s.compactMode ? 1.5 : 3.5),
        padding: EdgeInsets.symmetric(
          horizontal: 12,
          vertical: s.compactMode ? 5 : 8,
        ),
        decoration: decoration,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Flexible(
              child: Text(
                text,
                style: s.font.apply(
                  TextStyle(
                    color: s.theme.textPrimary,
                    fontSize: s.fontSize,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              time,
              style: TextStyle(color: s.theme.textMuted, fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final s = settings;
        final t = s.theme;
        final hue = HSVColor.fromColor(s.accent).hue.clamp(0.0, 360.0);

        return Scaffold(
          backgroundColor: t.bg,
          appBar: AppBar(
            backgroundColor: t.surface,
            foregroundColor: t.textPrimary,
            elevation: 0,
            scrolledUnderElevation: 0,
            automaticallyImplyLeading: showBackButton,
            title: const Text('Оформление mux'),
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 110),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: t.border),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: ChatPatternBackground(
                      settings: s,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          children: [
                            _previewBubble(
                              s: s,
                              text: 'зацени кастом, шрифт и узор фона!',
                              isMe: false,
                              time: '18:56',
                            ),
                            _previewBubble(
                              s: s,
                              text: 'чистый exteraGram на X448 🔥',
                              isMe: true,
                              time: '18:56',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              _sectionTitle(
                'Тема фона (${MuxThemePreset.values.length})',
                t.textMuted,
              ),
              SizedBox(
                height: 82,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  children: [
                    for (final preset in MuxThemePreset.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => _touch(() => s.theme = preset),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            width: 124,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: preset.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: s.theme == preset
                                    ? s.accent
                                    : preset.border,
                                width: s.theme == preset ? 2 : 1,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 7,
                                      backgroundColor: preset.bg,
                                    ),
                                    const SizedBox(width: 4),
                                    CircleAvatar(
                                      radius: 7,
                                      backgroundColor: preset.surfaceElevated,
                                    ),
                                    const SizedBox(width: 4),
                                    CircleAvatar(
                                      radius: 7,
                                      backgroundColor: s.accent,
                                    ),
                                  ],
                                ),
                                Text(
                                  preset.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: preset.textPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              _sectionTitle('Акцентный цвет + палитра RGB', t.textMuted),
              _card(
                s,
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 11,
                        runSpacing: 11,
                        children: [
                          for (final color in MuxSettings.accentPalette)
                            InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () => _touch(() => s.accent = color),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                  border:
                                      s.accent.toARGB32() == color.toARGB32()
                                          ? Border.all(
                                              color: t.textPrimary,
                                              width: 2.6,
                                            )
                                          : null,
                                ),
                                child: s.accent.toARGB32() == color.toARGB32()
                                    ? Icon(
                                        Icons.check_rounded,
                                        size: 16,
                                        color: t.bg,
                                      )
                                    : null,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Свой оттенок',
                        style: TextStyle(color: t.textMuted, fontSize: 12),
                      ),
                      Slider(
                        value: hue,
                        max: 360,
                        activeColor: s.accent,
                        onChanged: (h) => _touch(
                          () => s.accent =
                              HSVColor.fromAHSV(1, h, 0.55, 0.94).toColor(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              _sectionTitle(
                'Шрифты (${MuxFontPreset.values.length}) и размер',
                t.textMuted,
              ),
              _card(
                s,
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final fp in MuxFontPreset.values)
                            ChoiceChip(
                              label: Text(
                                fp.label,
                                style: fp.apply(const TextStyle(fontSize: 13)),
                              ),
                              selected: s.font == fp,
                              onSelected: (_) => _touch(() => s.font = fp),
                              backgroundColor: t.surfaceElevated,
                              selectedColor: s.accent.withValues(alpha: 0.22),
                              side: BorderSide(
                                color: s.font == fp ? s.accent : t.border,
                              ),
                              labelStyle: TextStyle(
                                color: s.font == fp ? s.accent : t.textPrimary,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Text(
                            'Размер текста',
                            style: TextStyle(color: t.textPrimary, fontSize: 14),
                          ),
                          const Spacer(),
                          Text(
                            '${s.fontSize.toStringAsFixed(1)} px',
                            style: TextStyle(color: s.accent, fontSize: 13),
                          ),
                        ],
                      ),
                      Slider(
                        value: s.fontSize,
                        min: 12,
                        max: 19,
                        divisions: 14,
                        activeColor: s.accent,
                        onChanged: (v) => _touch(() => s.fontSize = v),
                      ),
                    ],
                  ),
                ),
              ),

              _sectionTitle('Пузыри, кружочки и фон чата', t.textMuted),
              _card(
                s,
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Стиль пузырей',
                        style: TextStyle(color: t.textMuted, fontSize: 12.5),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final bs in MuxBubbleStyle.values)
                            ChoiceChip(
                              label: Text(bs.label),
                              selected: s.bubbleStyle == bs,
                              onSelected: (_) =>
                                  _touch(() => s.bubbleStyle = bs),
                              backgroundColor: t.surfaceElevated,
                              selectedColor: s.accent.withValues(alpha: 0.22),
                              side: BorderSide(
                                color:
                                    s.bubbleStyle == bs ? s.accent : t.border,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Text(
                            'Скругление углов',
                            style: TextStyle(color: t.textPrimary, fontSize: 14),
                          ),
                          const Spacer(),
                          Text(
                            '${s.bubbleRadius.round()} px',
                            style: TextStyle(color: s.accent, fontSize: 13),
                          ),
                        ],
                      ),
                      Slider(
                        value: s.bubbleRadius,
                        min: 4,
                        max: 24,
                        divisions: 20,
                        activeColor: s.accent,
                        onChanged: (v) => _touch(() => s.bubbleRadius = v),
                      ),
                      Row(
                        children: [
                          Text(
                            'Размер кружочков',
                            style: TextStyle(color: t.textPrimary, fontSize: 14),
                          ),
                          const Spacer(),
                          Text(
                            '${s.circleSize.round()} px',
                            style: TextStyle(color: s.accent, fontSize: 13),
                          ),
                        ],
                      ),
                      Slider(
                        value: s.circleSize,
                        min: 170,
                        max: 250,
                        divisions: 16,
                        activeColor: s.accent,
                        onChanged: (v) => _touch(() => s.circleSize = v),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Узор фона чата',
                        style: TextStyle(color: t.textMuted, fontSize: 12.5),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final pat in MuxChatPattern.values)
                            ChoiceChip(
                              label: Text(pat.label),
                              selected: s.pattern == pat,
                              onSelected: (_) => _touch(() => s.pattern = pat),
                              backgroundColor: t.surfaceElevated,
                              selectedColor: s.accent.withValues(alpha: 0.22),
                              side: BorderSide(
                                color: s.pattern == pat ? s.accent : t.border,
                              ),
                              labelStyle: TextStyle(
                                color:
                                    s.pattern == pat ? s.accent : t.textPrimary,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              _sectionTitle('Интерфейс и панель навигации', t.textMuted),
              _card(
                s,
                Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                      child: Wrap(
                        spacing: 8,
                        children: [
                          for (final ns in MuxNavStyle.values)
                            ChoiceChip(
                              label: Text(ns.label),
                              selected: s.navStyle == ns,
                              onSelected: (_) => _touch(() => s.navStyle = ns),
                              backgroundColor: t.surfaceElevated,
                              selectedColor: s.accent.withValues(alpha: 0.22),
                            ),
                        ],
                      ),
                    ),
                    SwitchListTile(
                      title: Text(
                        'Хвостики у пузырей',
                        style: TextStyle(color: t.textPrimary, fontSize: 14.5),
                      ),
                      value: s.bubbleTail,
                      activeThumbColor: s.accent,
                      onChanged: (v) => _touch(() => s.bubbleTail = v),
                    ),
                    Divider(height: 1, indent: 16, color: t.border),
                    SwitchListTile(
                      title: Text(
                        'Компактные сообщения',
                        style: TextStyle(color: t.textPrimary, fontSize: 14.5),
                      ),
                      value: s.compactMode,
                      activeThumbColor: s.accent,
                      onChanged: (v) => _touch(() => s.compactMode = v),
                    ),
                    Divider(height: 1, indent: 16, color: t.border),
                    SwitchListTile(
                      title: Text(
                        'Аватарки собеседников в чате',
                        style: TextStyle(color: t.textPrimary, fontSize: 14.5),
                      ),
                      value: s.showAvatarsInChat,
                      activeThumbColor: s.accent,
                      onChanged: (v) => _touch(() => s.showAvatarsInChat = v),
                    ),
                    Divider(height: 1, indent: 16, color: t.border),
                    SwitchListTile(
                      title: Text(
                        'Бейдж шифрования E2EE в шапке',
                        style: TextStyle(color: t.textPrimary, fontSize: 14.5),
                      ),
                      value: s.showCryptoBadge,
                      activeThumbColor: s.accent,
                      onChanged: (v) => _touch(() => s.showCryptoBadge = v),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
