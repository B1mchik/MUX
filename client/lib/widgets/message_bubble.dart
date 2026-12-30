import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/chat_message.dart';
import '../models/mux_settings.dart';
import '../models/user_profile.dart';
import '../services/crypto_service.dart';
import 'profile_avatar.dart';
import 'video_note_bubble.dart';
import 'voice_player_bubble.dart';

class MessageBubble extends StatelessWidget {
  final ChatMessage message;
  final bool isMe;
  final MuxSettings settings;
  final UserProfile? senderProfile;
  final VoidCallback? onSenderTap;

  const MessageBubble({
    super.key,
    required this.message,
    required this.isMe,
    required this.settings,
    this.senderProfile,
    this.onSenderTap,
  });

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  void _openImageViewer(BuildContext context, Uint8List bytes) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.92),
      builder: (ctx) => Stack(
        children: [
          Center(
            child: InteractiveViewer(
              minScale: 0.5,
              maxScale: 4.0,
              child: Image.memory(bytes),
            ),
          ),
          Positioned(
            top: 16,
            right: 16,
            child: IconButton(
              onPressed: () => Navigator.of(ctx).pop(),
              style: IconButton.styleFrom(
                backgroundColor:
                    settings.theme.surface.withValues(alpha: 0.85),
                foregroundColor: settings.theme.textPrimary,
              ),
              icon: const Icon(Icons.close_rounded),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final t = settings.theme;

    if (message.kind == MuxContentKind.image && message.mediaBytes != null) {
      final bytes = message.mediaBytes!;
      return GestureDetector(
        onTap: () => _openImageViewer(context, bytes),
        child: ClipRRect(
          borderRadius:
              BorderRadius.circular((settings.bubbleRadius - 4).clamp(6, 20)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300, maxHeight: 360),
            child: Image.memory(
              bytes,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  '⚠ Не удалось отобразить изображение',
                  style: TextStyle(color: Colors.redAccent, fontSize: 13),
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (message.kind == MuxContentKind.voice && message.mediaBytes != null) {
      return VoicePlayerBubble(
        messageId: message.id,
        audioBytes: message.mediaBytes!,
        initialDurationMs: message.durationMs ?? 0,
        isMe: isMe,
        accentColor: settings.accent,
        mutedColor: t.textMuted,
      );
    }

    if (message.kind == MuxContentKind.videoNote &&
        message.mediaBytes != null) {
      return VideoNoteBubble(
        messageId: message.id,
        videoBytes: message.mediaBytes!,
        durationMs: message.durationMs ?? 0,
        isMe: isMe,
        size: settings.circleSize,
        accentColor: settings.accent,
      );
    }

    return SelectableText(
      message.payload,
      style: settings.font.apply(
        TextStyle(
          color: t.textPrimary,
          fontSize: settings.fontSize,
          height: settings.compactMode ? 1.25 : 1.38,
        ),
      ),
    );
  }

  BoxDecoration? _bubbleDecoration(BorderRadius radius) {
    if (message.kind == MuxContentKind.videoNote) return null;

    final t = settings.theme;
    final accent = settings.accent;

    return switch (settings.bubbleStyle) {
      MuxBubbleStyle.classic => BoxDecoration(
          color: isMe ? settings.outgoingBubble : t.surfaceElevated,
          borderRadius: radius,
          border: Border.all(
            color: isMe ? accent.withValues(alpha: 0.30) : t.border,
          ),
        ),
      MuxBubbleStyle.gradient => BoxDecoration(
          gradient: isMe
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.lerp(t.surfaceElevated, accent, 0.34)!,
                    Color.lerp(t.surface, accent, 0.16)!,
                  ],
                )
              : LinearGradient(
                  colors: [t.surfaceElevated, t.surface],
                ),
          borderRadius: radius,
          border: Border.all(
            color: isMe ? accent.withValues(alpha: 0.42) : t.border,
          ),
        ),
      MuxBubbleStyle.outlined => BoxDecoration(
          color: (isMe ? accent : t.surfaceElevated).withValues(alpha: 0.08),
          borderRadius: radius,
          border: Border.all(
            color: isMe ? accent.withValues(alpha: 0.65) : t.border,
            width: 1.3,
          ),
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final r = settings.bubbleRadius;
    final tail = settings.bubbleTail ? (r * 0.25).clamp(2.0, 6.0) : r;
    final radius = BorderRadius.only(
      topLeft: Radius.circular(r),
      topRight: Radius.circular(r),
      bottomLeft: Radius.circular(isMe ? r : tail),
      bottomRight: Radius.circular(isMe ? tail : r),
    );

    final isImage = message.kind == MuxContentKind.image;
    final isVideo = message.kind == MuxContentKind.videoNote;
    final t = settings.theme;
    final showPeerAvatar =
        !isMe && settings.showAvatarsInChat && senderProfile != null;

    final bubble = Container(
      margin: EdgeInsets.symmetric(vertical: settings.compactMode ? 2 : 4),
      padding: isVideo
          ? EdgeInsets.zero
          : (isImage
              ? const EdgeInsets.fromLTRB(5, 5, 5, 5)
              : EdgeInsets.fromLTRB(
                  12,
                  settings.compactMode ? 6 : 8,
                  12,
                  settings.compactMode ? 4 : 6,
                )),
      decoration: _bubbleDecoration(radius),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildContent(context),
          const SizedBox(height: 3),
          Padding(
            padding: EdgeInsets.only(right: (isImage || isVideo) ? 6 : 0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _formatTime(message.dateTime),
                  style: TextStyle(color: t.textMuted, fontSize: 10.5),
                ),
                if (isMe) ...[
                  const SizedBox(width: 4),
                  Icon(
                    Icons.done_all_rounded,
                    size: 13.5,
                    color: settings.accent,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 210),
      curve: Curves.easeOutCubic,
      builder: (context, anim, child) {
        return Opacity(
          opacity: anim,
          child: Transform.translate(
            offset:
                Offset(isMe ? 10 * (1 - anim) : -10 * (1 - anim), 6 * (1 - anim)),
            child: child,
          ),
        );
      },
      child: Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: showPeerAvatar
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8, bottom: 4),
                      child: GestureDetector(
                        onTap: onSenderTap,
                        child: ProfileAvatar(
                          name: message.from,
                          profile: senderProfile!,
                          radius: 15,
                          ringColor: t.bg,
                        ),
                      ),
                    ),
                    Flexible(child: bubble),
                  ],
                )
              : bubble,
        ),
      ),
    );
  }
}
