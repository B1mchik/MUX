import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum PresenceStatus { online, dnd, away }

class UserProfile {
  final String displayName;
  final String bio;
  final String statusText;
  final PresenceStatus presence;
  final Color avatarColor;

  const UserProfile({
    this.displayName = '',
    this.bio = '',
    this.statusText = '',
    this.presence = PresenceStatus.online,
    this.avatarColor = MuxColors.accent,
  });

  Color get presenceColor {
    return switch (presence) {
      PresenceStatus.online => MuxColors.success,
      PresenceStatus.dnd => MuxColors.error,
      PresenceStatus.away => MuxColors.warning,
    };
  }

  String get presenceLabel {
    return switch (presence) {
      PresenceStatus.online => 'в сети',
      PresenceStatus.dnd => 'не беспокоить',
      PresenceStatus.away => 'отошёл',
    };
  }

  static const List<Color> avatarPalette = [
    MuxColors.accent, // soft lavender
    MuxColors.success, // sage green
    MuxColors.warning, // warm amber
    MuxColors.error, // muted coral
    Color(0xFF61AFEF), // dusty blue
    Color(0xFF56B6C2), // muted teal
  ];
}
