import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/mux_settings.dart';
import '../models/user_profile.dart';
import '../services/profile_storage.dart';
import '../theme/app_theme.dart';
import 'profile_avatar.dart';

class ProfileDialog extends StatefulWidget {
  final String username;
  final UserProfile initial;

  const ProfileDialog({
    super.key,
    required this.username,
    required this.initial,
  });

  @override
  State<ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<ProfileDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _bioCtrl;
  late final TextEditingController _statusCtrl;
  late final TextEditingController _trackTitleCtrl;
  late final TextEditingController _trackArtistCtrl;
  late final TextEditingController _birthdayCtrl;
  late final TextEditingController _locationCtrl;

  late PresenceStatus _presence;
  late Color _avatarColor;
  late String _avatarB64;
  late AvatarShape _avatarShape;
  late Color _bannerColor;
  late Color _bannerColor2;
  late String _bannerB64;
  late BannerPattern _bannerPattern;
  late Color _accentColor;
  late Color _cardColor;
  late String _fontId;
  late ProfileBadge _badge;
  late String _statusEmoji;
  late BannerPattern _nowPlayingPattern;
  bool _busyPhoto = false;

  @override
  void initState() {
    super.initState();
    final p = widget.initial;
    _nameCtrl = TextEditingController(text: p.displayName);
    _bioCtrl = TextEditingController(text: p.bio);
    _statusCtrl = TextEditingController(text: p.statusText);
    _trackTitleCtrl = TextEditingController(text: p.nowPlayingTitle);
    _trackArtistCtrl = TextEditingController(text: p.nowPlayingArtist);
    _birthdayCtrl = TextEditingController(text: p.birthday);
    _locationCtrl = TextEditingController(text: p.locationTag);

    _presence = p.presence;
    _avatarColor = p.avatarColor;
    _avatarB64 = p.avatarB64;
    _avatarShape = p.avatarShape;
    _bannerColor = p.bannerColor;
    _bannerColor2 = p.bannerColor2;
    _bannerB64 = p.bannerB64;
    _bannerPattern = p.bannerPattern;
    _accentColor = p.accentColor;
    _cardColor = p.cardColor;
    _fontId = p.fontId;
    _badge = p.badge;
    _statusEmoji = p.statusEmoji;
    _nowPlayingPattern = p.nowPlayingPattern;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _bioCtrl.dispose();
    _statusCtrl.dispose();
    _trackTitleCtrl.dispose();
    _trackArtistCtrl.dispose();
    _birthdayCtrl.dispose();
    _locationCtrl.dispose();
    super.dispose();
  }

  UserProfile _buildDraft() => UserProfile(
        displayName: _nameCtrl.text.trim(),
        bio: _bioCtrl.text.trim(),
        statusText: _statusCtrl.text.trim(),
        statusEmoji: _statusEmoji,
        presence: _presence,
        avatarColor: _avatarColor,
        avatarB64: _avatarB64,
        avatarShape: _avatarShape,
        bannerColor: _bannerColor,
        bannerColor2: _bannerColor2,
        bannerB64: _bannerB64,
        bannerPattern: _bannerPattern,
        accentColor: _accentColor,
        cardColor: _cardColor,
        fontId: _fontId,
        badge: _badge,
        nowPlayingTitle: _trackTitleCtrl.text.trim(),
        nowPlayingArtist: _trackArtistCtrl.text.trim(),
        nowPlayingPattern: _nowPlayingPattern,
        birthday: _birthdayCtrl.text.trim(),
        locationTag: _locationCtrl.text.trim(),
      );

  Future<void> _pickPhoto({required bool isBanner}) async {
    if (_busyPhoto) return;
    setState(() => _busyPhoto = true);
    try {
      final files = await FilePicker.pickFiles(type: FileType.image);
      if (files.isEmpty || files.first.path == null) return;
      final raw = await File(files.first.path!).readAsBytes();
      final b64 = await ProfileStorage.compressImageToBase64(
        raw,
        maxSide: isBanner ? 340 : 180,
        maxB64Chars: isBanner ? 180000 : 110000,
      );
      if (!mounted) return;
      setState(() {
        if (isBanner) {
          _bannerB64 = b64;
        } else {
          _avatarB64 = b64;
        }
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: MuxColors.surfaceElevated,
          content: Text(
            'Не удалось загрузить фото: $e',
            style: const TextStyle(color: MuxColors.error),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busyPhoto = false);
    }
  }

  InputDecoration _decoration(String label, String hint) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: MuxColors.border),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: const TextStyle(color: MuxColors.textMuted),
      filled: true,
      fillColor: MuxColors.surfaceElevated,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: _accentColor, width: 1.4),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(
          text.toUpperCase(),
          style: const TextStyle(
            color: MuxColors.textMuted,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.7,
          ),
        ),
      );

  Widget _colorRow(
    List<Color> palette,
    Color selected,
    ValueChanged<Color> onPick,
  ) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final color in palette)
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => onPick(color),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: selected.toARGB32() == color.toARGB32()
                    ? Border.all(color: Colors.white, width: 2.5)
                    : Border.all(color: Colors.white24, width: 1),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final draft = _buildDraft();
    final hue = HSVColor.fromColor(_accentColor).hue.clamp(0.0, 360.0);

    return Dialog(
      backgroundColor: MuxColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: MuxColors.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 720),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
              decoration: BoxDecoration(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(20)),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [_bannerColor, _bannerColor2],
                ),
              ),
              child: Row(
                children: [
                  ProfileAvatar(
                    name: widget.username,
                    profile: draft,
                    radius: 28,
                    showPresenceDot: true,
                    ringColor: _bannerColor,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                draft.displayName.isNotEmpty
                                    ? draft.displayName
                                    : widget.username,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: draft.fontPreset.apply(
                                  const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  preserveWeight: true,
                                ),
                              ),
                            ),
                            if (_badge != ProfileBadge.none) ...[
                              const SizedBox(width: 6),
                              ProfileBadgeIcon(
                                badge: _badge,
                                color: Colors.white,
                                size: 18,
                              ),
                            ],
                            if (_statusEmoji.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Text(_statusEmoji),
                            ],
                          ],
                        ),
                        Text(
                          '@${widget.username} • видно всем',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed:
                              _busyPhoto ? null : () => _pickPhoto(isBanner: false),
                          icon: const Icon(Icons.face_retouching_natural, size: 18),
                          label: const Text('Аватарка'),
                        ),
                        if (_avatarB64.isNotEmpty)
                          IconButton(
                            tooltip: 'Удалить фото аватарки',
                            onPressed: () => setState(() => _avatarB64 = ''),
                            icon: const Icon(
                              Icons.delete_outline,
                              color: MuxColors.error,
                            ),
                          ),
                        FilledButton.tonalIcon(
                          onPressed:
                              _busyPhoto ? null : () => _pickPhoto(isBanner: true),
                          icon: const Icon(Icons.wallpaper_rounded, size: 18),
                          label: const Text('Обложка'),
                        ),
                        if (_bannerB64.isNotEmpty)
                          IconButton(
                            tooltip: 'Удалить обложку',
                            onPressed: () => setState(() => _bannerB64 = ''),
                            icon: const Icon(
                              Icons.delete_outline,
                              color: MuxColors.error,
                            ),
                          ),
                      ],
                    ),

                    const SizedBox(height: 12),
                    TextField(
                      controller: _nameCtrl,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(color: MuxColors.textPrimary),
                      decoration: _decoration('Отображаемое имя', widget.username),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _bioCtrl,
                      maxLines: 2,
                      style: const TextStyle(color: MuxColors.textPrimary),
                      decoration: _decoration('О себе', 'пишу мессенджер на C++'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _statusCtrl,
                      style: const TextStyle(color: MuxColors.textPrimary),
                      decoration: _decoration('Статус', 'в коде / кофе / сплю'),
                    ),

                    _label('Присутствие'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final entry in const [
                          (PresenceStatus.online, 'в сети', MuxColors.success),
                          (PresenceStatus.away, 'отошёл', MuxColors.warning),
                          (PresenceStatus.dnd, 'не беспокоить', MuxColors.error),
                        ])
                          ChoiceChip(
                            label: Text(entry.$2),
                            selected: _presence == entry.$1,
                            onSelected: (_) =>
                                setState(() => _presence = entry.$1),
                            backgroundColor: MuxColors.surfaceElevated,
                            selectedColor: entry.$3.withValues(alpha: 0.2),
                            side: BorderSide(
                              color: _presence == entry.$1
                                  ? entry.$3
                                  : MuxColors.border,
                            ),
                            labelStyle: TextStyle(
                              color: _presence == entry.$1
                                  ? entry.$3
                                  : MuxColors.textMuted,
                            ),
                          ),
                      ],
                    ),

                    _label('Бейдж рядом с именем'),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final b in ProfileBadge.values)
                          ChoiceChip(
                            avatar: b == ProfileBadge.none
                                ? null
                                : ProfileBadgeIcon(
                                    badge: b,
                                    color: _badge == b
                                        ? _accentColor
                                        : MuxColors.textMuted,
                                    size: 16,
                                  ),
                            label: Text(b.label),
                            selected: _badge == b,
                            onSelected: (_) => setState(() => _badge = b),
                            backgroundColor: MuxColors.surfaceElevated,
                            selectedColor:
                                _accentColor.withValues(alpha: 0.22),
                            labelStyle: TextStyle(
                              fontSize: 12,
                              color: _badge == b
                                  ? _accentColor
                                  : MuxColors.textPrimary,
                            ),
                          ),
                      ],
                    ),

                    _label('Эмодзи-статус'),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final em in UserProfile.emojiPresets)
                          ChoiceChip(
                            label: Text(em.isEmpty ? 'Нет' : em),
                            selected: _statusEmoji == em,
                            onSelected: (_) =>
                                setState(() => _statusEmoji = em),
                            backgroundColor: MuxColors.surfaceElevated,
                            selectedColor:
                                _accentColor.withValues(alpha: 0.22),
                          ),
                      ],
                    ),

                    _label('Шрифт профиля (видят другие)'),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final fp in MuxFontPreset.values)
                          ChoiceChip(
                            label: Text(
                              fp.label,
                              style: fp.apply(const TextStyle(fontSize: 12.5)),
                            ),
                            selected: _fontId == fp.name,
                            onSelected: (_) =>
                                setState(() => _fontId = fp.name),
                            backgroundColor: MuxColors.surfaceElevated,
                            selectedColor:
                                _accentColor.withValues(alpha: 0.22),
                            labelStyle: TextStyle(
                              color: _fontId == fp.name
                                  ? _accentColor
                                  : MuxColors.textPrimary,
                            ),
                          ),
                      ],
                    ),

                    _label('Форма аватарки'),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final sh in AvatarShape.values)
                          ChoiceChip(
                            label: Text(sh.label),
                            selected: _avatarShape == sh,
                            onSelected: (_) =>
                                setState(() => _avatarShape = sh),
                            backgroundColor: MuxColors.surfaceElevated,
                            selectedColor:
                                _accentColor.withValues(alpha: 0.22),
                          ),
                      ],
                    ),

                    _label('Акцент профиля + оттенок RGB'),
                    _colorRow(
                      MuxSettings.accentPalette,
                      _accentColor,
                      (c) => setState(() => _accentColor = c),
                    ),
                    const SizedBox(height: 8),
                    Slider(
                      value: hue,
                      max: 360,
                      activeColor: _accentColor,
                      onChanged: (h) => setState(
                        () => _accentColor =
                            HSVColor.fromAHSV(1, h, 0.55, 0.92).toColor(),
                      ),
                    ),

                    _label('Цвет аватарки / Градиент обложки / Карточки'),
                    _colorRow(
                      UserProfile.avatarPalette,
                      _avatarColor,
                      (c) => setState(() => _avatarColor = c),
                    ),
                    const SizedBox(height: 10),
                    _colorRow(
                      UserProfile.bannerPalette,
                      _bannerColor,
                      (c) => setState(() {
                        _bannerColor = c;
                        _bannerColor2 = Color.lerp(c, Colors.black, 0.45)!;
                      }),
                    ),
                    const SizedBox(height: 10),
                    _colorRow(
                      UserProfile.cardPalette,
                      _cardColor,
                      (c) => setState(() => _cardColor = c),
                    ),

                    _label('Узор на обложке и карточке трека'),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final pat in BannerPattern.values)
                          ChoiceChip(
                            label: Text(pat.label),
                            selected: _bannerPattern == pat,
                            onSelected: (_) => setState(() {
                              _bannerPattern = pat;
                              _nowPlayingPattern = pat;
                            }),
                            backgroundColor: MuxColors.surfaceElevated,
                            selectedColor:
                                _accentColor.withValues(alpha: 0.22),
                          ),
                      ],
                    ),

                    _label('Сейчас играет'),
                    TextField(
                      controller: _trackTitleCtrl,
                      style: const TextStyle(color: MuxColors.textPrimary),
                      decoration: _decoration('Трек', 'Therapy Session'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _trackArtistCtrl,
                      style: const TextStyle(color: MuxColors.textPrimary),
                      decoration: _decoration('Исполнитель', 'NF'),
                    ),

                    _label('Дополнительно'),
                    TextField(
                      controller: _locationCtrl,
                      style: const TextStyle(color: MuxColors.textPrimary),
                      decoration:
                          _decoration('Локация / тег', 'DC2, Amsterdam, NL'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _birthdayCtrl,
                      style: const TextStyle(color: MuxColors.textPrimary),
                      decoration: _decoration('День рождения', '03 июн.'),
                    ),
                  ],
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Отмена'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(_buildDraft()),
                    child: const Text('Сохранить'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
