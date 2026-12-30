import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/chat_message.dart';
import '../models/mux_settings.dart';
import '../models/user_profile.dart';
import '../services/crypto_service.dart';
import '../theme/app_theme.dart';
import '../widgets/chat_pattern_background.dart';
import '../widgets/profile_avatar.dart';

class ProfileViewScreen extends StatefulWidget {
  final String username;
  final UserProfile profile;
  final ValueListenable<UserProfile>? profileListenable;
  final MuxSettings settings;
  final bool isMe;
  final bool isOnline;
  final bool showBackButton;
  final String? fingerprint;
  final List<ChatMessage> mediaMessages;
  final VoidCallback? onPickPhoto;
  final VoidCallback? onEdit;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onMessage;
  final VoidCallback? onShowFingerprint;

  const ProfileViewScreen({
    super.key,
    required this.username,
    required this.profile,
    this.profileListenable,
    required this.settings,
    required this.isMe,
    required this.isOnline,
    this.showBackButton = true,
    this.fingerprint,
    this.mediaMessages = const [],
    this.onPickPhoto,
    this.onEdit,
    this.onOpenSettings,
    this.onMessage,
    this.onShowFingerprint,
  });

  @override
  State<ProfileViewScreen> createState() => _ProfileViewScreenState();
}

class _ProfileViewScreenState extends State<ProfileViewScreen> {
  int _activeTab = 0;

  Widget _actionPill({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
  }) {
    final enabled = onTap != null;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.42),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 20,
                color: enabled ? Colors.white : Colors.white38,
              ),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: enabled ? Colors.white : Colors.white38,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoTile({
    required UserProfile profile,
    required String value,
    required String label,
    required Color textPrimary,
    required Color textMuted,
    IconData? trailingIcon,
    Color? trailingColor,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: profile.fontPreset.apply(
                      TextStyle(
                        color: textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: TextStyle(color: textMuted, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            if (trailingIcon != null)
              Icon(trailingIcon, color: trailingColor ?? textMuted, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, UserProfile p) {
    final t = widget.settings.theme;
    final accent = p.accentColor;
    final cardBg = p.cardColor;

    final bannerBytes = tryDecodeAvatarBytes(p.bannerB64);
    final avatarBytes = tryDecodeAvatarBytes(p.avatarB64);
    final displayName =
        p.displayName.trim().isNotEmpty ? p.displayName.trim() : widget.username;
    final statusLine = p.statusText.trim().isNotEmpty
        ? p.statusText.trim()
        : (widget.isOnline ? p.presenceLabel : 'оффлайн');
    final dotColor = widget.isOnline ? p.presenceColor : t.textMuted;

    final mediaItems = widget.mediaMessages
        .where(
          (m) =>
              m.kind == MuxContentKind.image ||
              m.kind == MuxContentKind.videoNote ||
              m.kind == MuxContentKind.voice,
        )
        .toList();

    return Scaffold(
      backgroundColor: t.bg,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Stack(
              children: [
                Positioned.fill(
                  child: bannerBytes != null
                      ? Image.memory(
                          bannerBytes,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        )
                      : (avatarBytes != null
                          ? ImageFiltered(
                              imageFilter:
                                  ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                              child: Image.memory(
                                avatarBytes,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                              ),
                            )
                          : Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [p.bannerColor, p.bannerColor2],
                                ),
                              ),
                            )),
                ),
                Positioned.fill(
                  child: CustomPaint(
                    painter: ProfilePatternPainter(
                      pattern: p.bannerPattern,
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.22),
                          Colors.black.withValues(alpha: 0.56),
                          t.bg,
                        ],
                        stops: const [0.0, 0.66, 1.0],
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            if (widget.showBackButton)
                              IconButton(
                                onPressed: () => Navigator.of(context).pop(),
                                icon: const Icon(Icons.arrow_back_rounded),
                                color: Colors.white,
                              )
                            else
                              const SizedBox(width: 48),
                            const Spacer(),
                            if (widget.isMe && widget.onEdit != null)
                              IconButton(
                                onPressed: widget.onEdit,
                                icon: const Icon(Icons.more_vert_rounded),
                                color: Colors.white,
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              p.avatarShape == AvatarShape.circle ? 64 : 26,
                            ),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.55),
                              width: 2,
                            ),
                          ),
                          child: ProfileAvatar(
                            name: widget.username,
                            profile: p,
                            radius: 50,
                            ringColor: t.bg,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: p.fontPreset.apply(
                                  const TextStyle(
                                    color: Colors.white,
                                    fontSize: 25,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  preserveWeight: true,
                                ),
                              ),
                            ),
                            if (p.badge != ProfileBadge.none) ...[
                              const SizedBox(width: 8),
                              ProfileBadgeIcon(
                                badge: p.badge,
                                color: Colors.white,
                                size: 22,
                              ),
                            ],
                            if (p.statusEmoji.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Text(
                                p.statusEmoji,
                                style: const TextStyle(fontSize: 22),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.shield_rounded,
                                    size: 12,
                                    color: MuxColors.success,
                                  ),
                                  SizedBox(width: 3),
                                  Text(
                                    'X448',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: dotColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                statusLine,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: p.fontPreset.apply(
                                  const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: Row(
                            children: widget.isMe
                                ? [
                                    _actionPill(
                                      icon: Icons.add_a_photo_outlined,
                                      label: 'Выбрать фото',
                                      onTap: widget.onPickPhoto,
                                    ),
                                    const SizedBox(width: 10),
                                    _actionPill(
                                      icon: Icons.edit_outlined,
                                      label: 'Изменить',
                                      onTap: widget.onEdit,
                                    ),
                                    const SizedBox(width: 10),
                                    _actionPill(
                                      icon: Icons.settings_outlined,
                                      label: 'Настройки',
                                      onTap: widget.onOpenSettings,
                                    ),
                                  ]
                                : [
                                    _actionPill(
                                      icon: Icons.chat_bubble_outline_rounded,
                                      label: 'Написать',
                                      onTap: widget.onMessage ??
                                          () => Navigator.of(context).pop(),
                                    ),
                                    const SizedBox(width: 10),
                                    _actionPill(
                                      icon: Icons.lock_outline_rounded,
                                      label: 'E2EE ключ',
                                      onTap: widget.onShowFingerprint,
                                    ),
                                    const SizedBox(width: 10),
                                    _actionPill(
                                      icon: Icons.close_rounded,
                                      label: 'Закрыть',
                                      onTap: () => Navigator.of(context).pop(),
                                    ),
                                  ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (p.hasNowPlaying)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Color.lerp(cardBg, accent, 0.14)!,
                          Color.lerp(cardBg, accent, 0.28)!,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: t.border),
                    ),
                    child: CustomPaint(
                      painter: ProfilePatternPainter(
                        pattern: p.nowPlayingPattern,
                        color: Colors.white.withValues(alpha: 0.08),
                        rightFade: true,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.music_note_rounded,
                                color: accent,
                                size: 28,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p.nowPlayingTitle.isNotEmpty
                                        ? p.nowPlayingTitle
                                        : 'Сейчас играет',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: p.fontPreset.apply(
                                      TextStyle(
                                        color: t.textPrimary,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      preserveWeight: true,
                                    ),
                                  ),
                                  if (p.nowPlayingArtist.isNotEmpty)
                                    Text(
                                      p.nowPlayingArtist,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: t.textMuted,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

          if (_activeTab == 0)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Container(
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: t.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      _infoTile(
                        profile: p,
                        value: p.bio.trim().isNotEmpty
                            ? p.bio.trim()
                            : 'Пока ничего о себе не указано',
                        label: 'О себе',
                        textPrimary: p.bio.trim().isNotEmpty
                            ? t.textPrimary
                            : t.textMuted,
                        textMuted: t.textMuted,
                      ),
                      Divider(height: 1, indent: 18, color: t.border),
                      _infoTile(
                        profile: p,
                        value: '@${widget.username}',
                        label: 'Имя пользователя',
                        textPrimary: t.textPrimary,
                        textMuted: t.textMuted,
                        trailingIcon: Icons.alternate_email_rounded,
                        trailingColor: accent,
                      ),
                      if (p.locationTag.trim().isNotEmpty) ...[
                        Divider(height: 1, indent: 18, color: t.border),
                        _infoTile(
                          profile: p,
                          value: p.locationTag.trim(),
                          label: 'Регион / сервер',
                          textPrimary: t.textPrimary,
                          textMuted: t.textMuted,
                          trailingIcon: Icons.dns_outlined,
                          trailingColor: accent,
                        ),
                      ],
                      if (p.birthday.trim().isNotEmpty) ...[
                        Divider(height: 1, indent: 18, color: t.border),
                        _infoTile(
                          profile: p,
                          value: p.birthday.trim(),
                          label: 'День рождения',
                          textPrimary: t.textPrimary,
                          textMuted: t.textMuted,
                          trailingIcon: Icons.calendar_today_rounded,
                          trailingColor: accent,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            )
          else if (_activeTab == 1)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: t.border),
                  ),
                  child: mediaItems.isEmpty
                      ? Text(
                          'В диалоге пока нет медиафайлов (фото, ГС, кружочков)',
                          style: TextStyle(color: t.textMuted, fontSize: 13.5),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Медиа в чате: ${mediaItems.length}',
                              style: TextStyle(
                                color: t.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final m in mediaItems.take(12))
                                  Container(
                                    width: 72,
                                    height: 72,
                                    decoration: BoxDecoration(
                                      color: t.surfaceElevated,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: t.border),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: m.kind == MuxContentKind.image &&
                                            m.mediaBytes != null
                                        ? Image.memory(
                                            m.mediaBytes!,
                                            fit: BoxFit.cover,
                                          )
                                        : Icon(
                                            m.kind == MuxContentKind.videoNote
                                                ? Icons.videocam_rounded
                                                : Icons.mic_rounded,
                                            color: accent,
                                          ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                ),
              ),
            )
          else
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Container(
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: t.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      _infoTile(
                        profile: p,
                        value: 'X448-224 • AES-256-CTR • HMAC-SHA512',
                        label: 'Сквозное шифрование',
                        textPrimary: MuxColors.success,
                        textMuted: t.textMuted,
                        trailingIcon: Icons.lock_rounded,
                        trailingColor: MuxColors.success,
                        onTap: widget.onShowFingerprint,
                      ),
                      if (widget.fingerprint != null &&
                          widget.fingerprint!.isNotEmpty) ...[
                        Divider(height: 1, indent: 18, color: t.border),
                        _infoTile(
                          profile: p,
                          value: widget.fingerprint!,
                          label: 'Отпечаток SHA-512 (256 бит)',
                          textPrimary: t.textPrimary,
                          textMuted: t.textMuted,
                          trailingIcon: Icons.fingerprint_rounded,
                          trailingColor: MuxColors.success,
                          onTap: widget.onShowFingerprint,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 110),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final item in const [
                    (0, 'Профиль'),
                    (1, 'Медиа'),
                    (2, 'Шифрование'),
                  ])
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => _activeTab = item.$1),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Column(
                          children: [
                            Text(
                              item.$2,
                              style: TextStyle(
                                color: _activeTab == item.$1
                                    ? accent
                                    : t.textMuted,
                                fontSize: 13.5,
                                fontWeight: _activeTab == item.$1
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              height: 3,
                              width: _activeTab == item.$1 ? 26 : 0,
                              decoration: BoxDecoration(
                                color: accent,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final listenable = widget.profileListenable;
    if (listenable == null) {
      return _buildBody(context, widget.profile);
    }
    return ValueListenableBuilder<UserProfile>(
      valueListenable: listenable,
      builder: (context, liveProfile, _) => _buildBody(context, liveProfile),
    );
  }
}
