import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'mux_settings.dart';

enum PresenceStatus { online, dnd, away }

enum AvatarShape {
  circle(label: 'Круг'),
  squircle(label: 'Сквиркл'),
  rounded(label: 'Плитка');

  final String label;
  const AvatarShape({required this.label});

  static AvatarShape byName(String? name) => AvatarShape.values.firstWhere(
        (e) => e.name == name,
        orElse: () => AvatarShape.circle,
      );
}

enum ProfileBadge {
  none(label: 'Нет'),
  octocat(label: 'GitHub'),
  verified(label: 'Галочка'),
  shield(label: 'Щит'),
  bolt(label: 'Молния'),
  terminal(label: 'Код'),
  crown(label: 'Корона'),
  star(label: 'Звезда'),
  music(label: 'Нота'),
  flame(label: 'Огонь'),
  heart(label: 'Сердце'),
  ghost(label: 'Призрак');

  final String label;
  const ProfileBadge({required this.label});

  static ProfileBadge byName(String? name) => ProfileBadge.values.firstWhere(
        (e) => e.name == name,
        orElse: () => ProfileBadge.none,
      );
}

enum BannerPattern {
  none(label: 'Чистый'),
  cats(label: 'Котики (TG)'),
  stars(label: 'Звёзды'),
  dots(label: 'Точки'),
  waves(label: 'Волны'),
  circuit(label: 'Схема');

  final String label;
  const BannerPattern({required this.label});

  static BannerPattern byName(String? name) => BannerPattern.values.firstWhere(
        (e) => e.name == name,
        orElse: () => BannerPattern.cats,
      );
}

class UserProfile {
  final String displayName;
  final String bio;
  final String statusText;
  final String statusEmoji;
  final PresenceStatus presence;
  final Color avatarColor;
  final String avatarB64;
  final AvatarShape avatarShape;
  final Color bannerColor;
  final Color bannerColor2;
  final String bannerB64;
  final BannerPattern bannerPattern;
  final Color accentColor;
  final Color cardColor;
  final String fontId;
  final ProfileBadge badge;
  final String nowPlayingTitle;
  final String nowPlayingArtist;
  final BannerPattern nowPlayingPattern;
  final String birthday;
  final String locationTag;

  const UserProfile({
    this.displayName = '',
    this.bio = '',
    this.statusText = '',
    this.statusEmoji = '',
    this.presence = PresenceStatus.online,
    this.avatarColor = MuxColors.accent,
    this.avatarB64 = '',
    this.avatarShape = AvatarShape.circle,
    this.bannerColor = const Color(0xFF2D2A3E),
    this.bannerColor2 = const Color(0xFF1A1E2B),
    this.bannerB64 = '',
    this.bannerPattern = BannerPattern.cats,
    this.accentColor = const Color(0xFF61AFEF),
    this.cardColor = const Color(0xFF1C2027),
    this.fontId = 'system',
    this.badge = ProfileBadge.none,
    this.nowPlayingTitle = '',
    this.nowPlayingArtist = '',
    this.nowPlayingPattern = BannerPattern.cats,
    this.birthday = '',
    this.locationTag = '',
  });

  MuxFontPreset get fontPreset => MuxFontPreset.byName(fontId);

  bool get isDefault =>
      displayName.isEmpty &&
      bio.isEmpty &&
      statusText.isEmpty &&
      statusEmoji.isEmpty &&
      presence == PresenceStatus.online &&
      avatarColor.toARGB32() == MuxColors.accent.toARGB32() &&
      avatarB64.isEmpty &&
      avatarShape == AvatarShape.circle &&
      bannerColor.toARGB32() == 0xFF2D2A3E &&
      bannerColor2.toARGB32() == 0xFF1A1E2B &&
      bannerB64.isEmpty &&
      bannerPattern == BannerPattern.cats &&
      accentColor.toARGB32() == 0xFF61AFEF &&
      cardColor.toARGB32() == 0xFF1C2027 &&
      fontId == 'system' &&
      badge == ProfileBadge.none &&
      nowPlayingTitle.isEmpty &&
      nowPlayingArtist.isEmpty &&
      nowPlayingPattern == BannerPattern.cats &&
      birthday.isEmpty &&
      locationTag.isEmpty;

  UserProfile copyWith({
    String? displayName,
    String? bio,
    String? statusText,
    String? statusEmoji,
    PresenceStatus? presence,
    Color? avatarColor,
    String? avatarB64,
    AvatarShape? avatarShape,
    Color? bannerColor,
    Color? bannerColor2,
    String? bannerB64,
    BannerPattern? bannerPattern,
    Color? accentColor,
    Color? cardColor,
    String? fontId,
    ProfileBadge? badge,
    String? nowPlayingTitle,
    String? nowPlayingArtist,
    BannerPattern? nowPlayingPattern,
    String? birthday,
    String? locationTag,
  }) {
    return UserProfile(
      displayName: displayName ?? this.displayName,
      bio: bio ?? this.bio,
      statusText: statusText ?? this.statusText,
      statusEmoji: statusEmoji ?? this.statusEmoji,
      presence: presence ?? this.presence,
      avatarColor: avatarColor ?? this.avatarColor,
      avatarB64: avatarB64 ?? this.avatarB64,
      avatarShape: avatarShape ?? this.avatarShape,
      bannerColor: bannerColor ?? this.bannerColor,
      bannerColor2: bannerColor2 ?? this.bannerColor2,
      bannerB64: bannerB64 ?? this.bannerB64,
      bannerPattern: bannerPattern ?? this.bannerPattern,
      accentColor: accentColor ?? this.accentColor,
      cardColor: cardColor ?? this.cardColor,
      fontId: fontId ?? this.fontId,
      badge: badge ?? this.badge,
      nowPlayingTitle: nowPlayingTitle ?? this.nowPlayingTitle,
      nowPlayingArtist: nowPlayingArtist ?? this.nowPlayingArtist,
      nowPlayingPattern: nowPlayingPattern ?? this.nowPlayingPattern,
      birthday: birthday ?? this.birthday,
      locationTag: locationTag ?? this.locationTag,
    );
  }

  Color get presenceColor => switch (presence) {
        PresenceStatus.online => MuxColors.success,
        PresenceStatus.dnd => MuxColors.error,
        PresenceStatus.away => MuxColors.warning,
      };

  String get presenceLabel => switch (presence) {
        PresenceStatus.online => 'в сети',
        PresenceStatus.dnd => 'не беспокоить',
        PresenceStatus.away => 'отошёл',
      };

  bool get hasNowPlaying =>
      nowPlayingTitle.trim().isNotEmpty || nowPlayingArtist.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
        'displayName': displayName,
        'bio': bio,
        'statusText': statusText,
        'statusEmoji': statusEmoji,
        'presence': presence.name,
        'avatarColor': avatarColor.toARGB32(),
        'avatarB64': avatarB64,
        'avatarShape': avatarShape.name,
        'bannerColor': bannerColor.toARGB32(),
        'bannerColor2': bannerColor2.toARGB32(),
        'bannerB64': bannerB64,
        'bannerPattern': bannerPattern.name,
        'accentColor': accentColor.toARGB32(),
        'cardColor': cardColor.toARGB32(),
        'fontId': fontId,
        'badge': badge.name,
        'nowPlayingTitle': nowPlayingTitle,
        'nowPlayingArtist': nowPlayingArtist,
        'nowPlayingPattern': nowPlayingPattern.name,
        'birthday': birthday,
        'locationTag': locationTag,
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final presStr = json['presence'] as String? ?? 'online';
    final presence = PresenceStatus.values.firstWhere(
      (p) => p.name == presStr,
      orElse: () => PresenceStatus.online,
    );
    return UserProfile(
      displayName: json['displayName'] as String? ?? '',
      bio: json['bio'] as String? ?? '',
      statusText: json['statusText'] as String? ?? '',
      statusEmoji: json['statusEmoji'] as String? ?? '',
      presence: presence,
      avatarColor: Color(
        json['avatarColor'] as int? ?? MuxColors.accent.toARGB32(),
      ),
      avatarB64: json['avatarB64'] as String? ?? '',
      avatarShape: AvatarShape.byName(json['avatarShape'] as String?),
      bannerColor: Color(json['bannerColor'] as int? ?? 0xFF2D2A3E),
      bannerColor2: Color(json['bannerColor2'] as int? ?? 0xFF1A1E2B),
      bannerB64: json['bannerB64'] as String? ?? '',
      bannerPattern: BannerPattern.byName(json['bannerPattern'] as String?),
      accentColor: Color(json['accentColor'] as int? ?? 0xFF61AFEF),
      cardColor: Color(json['cardColor'] as int? ?? 0xFF1C2027),
      fontId: json['fontId'] as String? ?? 'system',
      badge: ProfileBadge.byName(json['badge'] as String?),
      nowPlayingTitle: json['nowPlayingTitle'] as String? ?? '',
      nowPlayingArtist: json['nowPlayingArtist'] as String? ?? '',
      nowPlayingPattern:
          BannerPattern.byName(json['nowPlayingPattern'] as String?),
      birthday: json['birthday'] as String? ?? '',
      locationTag: json['locationTag'] as String? ?? '',
    );
  }

  static const List<Color> avatarPalette = [
    MuxColors.accent,
    MuxColors.success,
    MuxColors.warning,
    MuxColors.error,
    Color(0xFF61AFEF),
    Color(0xFF56B6C2),
    Color(0xFFF472B6),
    Color(0xFF818CF8),
    Color(0xFFFB923C),
    Color(0xFF34D399),
  ];

  static const List<Color> bannerPalette = [
    Color(0xFF2D2A3E),
    Color(0xFF1A2A3A),
    Color(0xFF1B332A),
    Color(0xFF3B1E2E),
    Color(0xFF2C221E),
    Color(0xFF1E2235),
    Color(0xFF2F3E46),
    Color(0xFF0F172A),
  ];

  static const List<Color> cardPalette = [
    Color(0xFF1C2027),
    Color(0xFF141820),
    Color(0xFF1E1B2E),
    Color(0xFF162420),
    Color(0xFF261C1F),
    Color(0xFF0D0F14),
  ];

  static const List<String> emojiPresets = [
    '',
    '⚡',
    '💻',
    '🔒',
    '🎵',
    '🌙',
    '🔥',
    '☕',
    '🐧',
    '🎮',
    '🎧',
    '💤',
    '🌊',
    '🚀',
  ];
}
