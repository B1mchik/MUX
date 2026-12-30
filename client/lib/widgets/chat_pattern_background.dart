import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/mux_settings.dart';
import '../models/user_profile.dart';

class ChatPatternBackground extends StatelessWidget {
  final MuxSettings settings;
  final Widget child;

  const ChatPatternBackground({
    super.key,
    required this.settings,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _ChatPatternPainter(
        pattern: settings.pattern,
        bg: settings.theme.bg,
        accent: settings.accent,
        border: settings.theme.border,
      ),
      child: child,
    );
  }
}

class _ChatPatternPainter extends CustomPainter {
  final MuxChatPattern pattern;
  final Color bg;
  final Color accent;
  final Color border;

  const _ChatPatternPainter({
    required this.pattern,
    required this.bg,
    required this.accent,
    required this.border,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = bg);

    switch (pattern) {
      case MuxChatPattern.none:
        return;

      case MuxChatPattern.dots:
        final paint = Paint()..color = border.withValues(alpha: 0.45);
        const step = 26.0;
        for (var y = step / 2; y < size.height; y += step) {
          for (var x = step / 2; x < size.width; x += step) {
            canvas.drawCircle(Offset(x, y), 1.3, paint);
          }
        }

      case MuxChatPattern.grid:
        final paint = Paint()
          ..color = border.withValues(alpha: 0.28)
          ..strokeWidth = 0.8;
        const step = 34.0;
        for (var x = 0.0; x < size.width; x += step) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
        }
        for (var y = 0.0; y < size.height; y += step) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
        }

      case MuxChatPattern.glow:
        final g1 = Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.75, -0.7),
            radius: 1.0,
            colors: [accent.withValues(alpha: 0.16), Colors.transparent],
          ).createShader(rect);
        final g2 = Paint()
          ..shader = RadialGradient(
            center: const Alignment(0.85, 0.75),
            radius: 0.9,
            colors: [accent.withValues(alpha: 0.10), Colors.transparent],
          ).createShader(rect);
        canvas.drawRect(rect, g1);
        canvas.drawRect(rect, g2);

      case MuxChatPattern.stripes:
        final paint = Paint()
          ..color = border.withValues(alpha: 0.26)
          ..strokeWidth = 1.0;
        const gap = 22.0;
        for (var x = -size.height; x < size.width + size.height; x += gap) {
          canvas.drawLine(
            Offset(x, 0),
            Offset(x + size.height, size.height),
            paint,
          );
        }

      case MuxChatPattern.stars:
        final p1 = Paint()..color = accent.withValues(alpha: 0.18);
        final p2 = Paint()..color = border.withValues(alpha: 0.55);
        final rnd = math.Random(42);
        final count = ((size.width * size.height) / 3800).clamp(24, 180).toInt();
        for (var i = 0; i < count; i++) {
          final x = rnd.nextDouble() * size.width;
          final y = rnd.nextDouble() * size.height;
          final r = 0.8 + rnd.nextDouble() * 1.7;
          canvas.drawCircle(Offset(x, y), r, i % 4 == 0 ? p1 : p2);
        }

      case MuxChatPattern.waves:
        final paint = Paint()
          ..color = accent.withValues(alpha: 0.12)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1;
        for (var baseY = 18.0; baseY < size.height; baseY += 36.0) {
          final path = Path()..moveTo(0, baseY);
          for (var x = 0.0; x <= size.width; x += 16.0) {
            final y = baseY + math.sin((x + baseY) * 0.03) * 8.0;
            path.lineTo(x, y);
          }
          canvas.drawPath(path, paint);
        }

      case MuxChatPattern.doodle:
        final paint = Paint()
          ..color = accent.withValues(alpha: 0.11)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3;
        const step = 46.0;
        var row = 0;
        for (var y = 20.0; y < size.height; y += step) {
          final offset = (row.isOdd) ? step / 2 : 0.0;
          for (var x = 20.0 + offset; x < size.width; x += step) {
            final kind = ((x ~/ step) + row) % 3;
            if (kind == 0) {
              canvas.drawCircle(Offset(x, y), 6, paint);
            } else if (kind == 1) {
              final p = Path()
                ..moveTo(x, y - 6)
                ..lineTo(x + 6, y)
                ..lineTo(x, y + 6)
                ..lineTo(x - 6, y)
                ..close();
              canvas.drawPath(p, paint);
            } else {
              canvas.drawLine(Offset(x - 5, y - 5), Offset(x + 5, y + 5), paint);
              canvas.drawLine(Offset(x + 5, y - 5), Offset(x - 5, y + 5), paint);
            }
          }
          row++;
        }
    }
  }

  @override
  bool shouldRepaint(covariant _ChatPatternPainter old) =>
      old.pattern != pattern ||
      old.bg != bg ||
      old.accent != accent ||
      old.border != border;
}

class ProfilePatternPainter extends CustomPainter {
  final BannerPattern pattern;
  final Color color;
  final bool rightFade;

  const ProfilePatternPainter({
    required this.pattern,
    required this.color,
    this.rightFade = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (pattern == BannerPattern.none) return;

    final startX = rightFade ? size.width * 0.42 : 0.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    switch (pattern) {
      case BannerPattern.none:
        return;

      case BannerPattern.cats:
        const step = 34.0;
        var row = 0;
        for (var y = 10.0; y < size.height + 10; y += step) {
          final shift = row.isOdd ? step * 0.5 : 0.0;
          for (var x = startX + shift; x < size.width + 10; x += step) {
            final alphaFactor = rightFade
                ? ((x - startX) / (size.width - startX + 1)).clamp(0.15, 1.0)
                : 1.0;
            final p = Paint()
              ..color = color.withValues(alpha: color.a * alphaFactor);
            canvas.save();
            canvas.translate(x, y);
            canvas.rotate((row % 2 == 0) ? -0.18 : 0.16);
            final head = Path()
              ..moveTo(-8, -3)
              ..lineTo(-7, -10)
              ..lineTo(-2, -6)
              ..lineTo(2, -6)
              ..lineTo(7, -10)
              ..lineTo(8, -3)
              ..quadraticBezierTo(9, 6, 0, 7)
              ..quadraticBezierTo(-9, 6, -8, -3)
              ..close();
            canvas.drawPath(head, p);
            canvas.restore();
          }
          row++;
        }

      case BannerPattern.stars:
        const step = 30.0;
        var row = 0;
        for (var y = 12.0; y < size.height; y += step) {
          final shift = row.isOdd ? step / 2 : 0.0;
          for (var x = startX + shift; x < size.width; x += step) {
            final star = Path()
              ..moveTo(x, y - 6)
              ..lineTo(x + 2, y - 2)
              ..lineTo(x + 6, y)
              ..lineTo(x + 2, y + 2)
              ..lineTo(x, y + 6)
              ..lineTo(x - 2, y + 2)
              ..lineTo(x - 6, y)
              ..lineTo(x - 2, y - 2)
              ..close();
            canvas.drawPath(star, paint);
          }
          row++;
        }

      case BannerPattern.dots:
        const step = 18.0;
        for (var y = 8.0; y < size.height; y += step) {
          for (var x = startX + 8; x < size.width; x += step) {
            canvas.drawCircle(Offset(x, y), 2.1, paint);
          }
        }

      case BannerPattern.waves:
        for (var y = 12.0; y < size.height; y += 16.0) {
          final path = Path()..moveTo(startX, y);
          for (var x = startX; x <= size.width; x += 10.0) {
            path.lineTo(x, y + math.sin(x * 0.07 + y) * 4.5);
          }
          canvas.drawPath(path, stroke);
        }

      case BannerPattern.circuit:
        const step = 28.0;
        for (var y = 14.0; y < size.height; y += step) {
          for (var x = startX + 10; x < size.width; x += step) {
            canvas.drawCircle(Offset(x, y), 2.2, stroke);
            canvas.drawLine(Offset(x + 2.2, y), Offset(x + step - 8, y), stroke);
          }
        }
    }
  }

  @override
  bool shouldRepaint(covariant ProfilePatternPainter old) =>
      old.pattern != pattern ||
      old.color != color ||
      old.rightFade != rightFade;
}

