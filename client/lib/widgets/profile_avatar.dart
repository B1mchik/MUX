import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/user_profile.dart';

Uint8List? tryDecodeAvatarBytes(String b64) {
  if (b64.isEmpty) return null;
  try {
    return base64Decode(b64);
  } catch (_) {
    return null;
  }
}

class ProfileBadgeIcon extends StatelessWidget {
  final ProfileBadge badge;
  final Color color;
  final double size;

  const ProfileBadgeIcon({
    super.key,
    required this.badge,
    required this.color,
    this.size = 20,
  });

  @override
  Widget build(BuildContext context) {
    if (badge == ProfileBadge.none) return const SizedBox.shrink();

    if (badge == ProfileBadge.octocat) {
      return SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _OctocatPainter(color: color)),
      );
    }

    final icon = switch (badge) {
      ProfileBadge.none => Icons.circle,
      ProfileBadge.octocat => Icons.code,
      ProfileBadge.verified => Icons.verified_rounded,
      ProfileBadge.shield => Icons.shield_rounded,
      ProfileBadge.bolt => Icons.bolt_rounded,
      ProfileBadge.terminal => Icons.terminal_rounded,
      ProfileBadge.crown => Icons.workspace_premium_rounded,
      ProfileBadge.star => Icons.auto_awesome_rounded,
      ProfileBadge.music => Icons.music_note_rounded,
      ProfileBadge.flame => Icons.local_fire_department_rounded,
      ProfileBadge.heart => Icons.favorite_rounded,
      ProfileBadge.ghost => Icons.smart_toy_rounded,
    };

    return Icon(icon, size: size, color: color);
  }
}

class _OctocatPainter extends CustomPainter {
  final Color color;
  const _OctocatPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final bg = Paint()..color = color;
    final dark = Paint()..color = const Color(0xFF0D1117);

    canvas.drawCircle(Offset(w / 2, h / 2), w / 2, bg);

    final path = Path()
      ..moveTo(w * 0.25, h * 0.44)
      ..lineTo(w * 0.28, h * 0.24)
      ..lineTo(w * 0.40, h * 0.34)
      ..lineTo(w * 0.60, h * 0.34)
      ..lineTo(w * 0.72, h * 0.24)
      ..lineTo(w * 0.75, h * 0.44)
      ..quadraticBezierTo(w * 0.80, h * 0.62, w * 0.64, h * 0.70)
      ..lineTo(w * 0.64, h * 0.94)
      ..lineTo(w * 0.36, h * 0.94)
      ..lineTo(w * 0.36, h * 0.70)
      ..quadraticBezierTo(w * 0.20, h * 0.62, w * 0.25, h * 0.44)
      ..close();
    canvas.drawPath(path, dark);
  }

  @override
  bool shouldRepaint(covariant _OctocatPainter old) => old.color != color;
}

class ProfileAvatar extends StatelessWidget {
  final String name;
  final UserProfile profile;
  final double radius;
  final bool showPresenceDot;
  final Color? dotColor;
  final Color ringColor;

  const ProfileAvatar({
    super.key,
    required this.name,
    required this.profile,
    this.radius = 20,
    this.showPresenceDot = false,
    this.dotColor,
    required this.ringColor,
  });

  String get _initial {
    final source =
        profile.displayName.trim().isNotEmpty ? profile.displayName.trim() : name;
    return source.isEmpty ? '?' : source[0].toUpperCase();
  }

  BorderRadius _borderRadius(double size) {
    return switch (profile.avatarShape) {
      AvatarShape.circle => BorderRadius.circular(size),
      AvatarShape.squircle => BorderRadius.circular(size * 0.34),
      AvatarShape.rounded => BorderRadius.circular(size * 0.20),
    };
  }

  @override
  Widget build(BuildContext context) {
    final bytes = tryDecodeAvatarBytes(profile.avatarB64);
    final size = radius * 2;
    final br = _borderRadius(size);
    final dotSize = (radius * 0.52).clamp(9.0, 18.0);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: profile.avatarColor.withValues(alpha: 0.22),
            borderRadius: br,
          ),
          clipBehavior: Clip.antiAlias,
          child: bytes != null
              ? Image.memory(
                  bytes,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => _initialText(),
                )
              : _initialText(),
        ),
        if (showPresenceDot)
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: dotSize,
              height: dotSize,
              decoration: BoxDecoration(
                color: dotColor ?? profile.presenceColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: ringColor,
                  width: (radius * 0.1).clamp(1.6, 3.0),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _initialText() {
    return Center(
      child: Text(
        _initial,
        style: profile.fontPreset.apply(
          TextStyle(
            color: profile.avatarColor,
            fontSize: radius * 0.85,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
