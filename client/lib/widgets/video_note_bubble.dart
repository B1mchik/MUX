import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../services/media_codec.dart';
import '../theme/app_theme.dart';

class VideoNoteBubble extends StatefulWidget {
  final String messageId;
  final Uint8List videoBytes;
  final int durationMs;
  final String ext;
  final bool isMe;
  final double size;
  final Color? accentColor;

  const VideoNoteBubble({
    super.key,
    required this.messageId,
    required this.videoBytes,
    required this.durationMs,
    this.ext = 'mp4',
    required this.isMe,
    this.size = 210,
    this.accentColor,
  });

  @override
  State<VideoNoteBubble> createState() => _VideoNoteBubbleState();
}

class _VideoNoteBubbleState extends State<VideoNoteBubble> {
  bool get _supportsInlineVideo => Platform.isAndroid || Platform.isIOS;

  VideoPlayerController? _controller;
  String? _tempPath;
  bool _loading = false;
  bool _playing = false;

  @override
  void dispose() {
    _controller?.dispose();
    final path = _tempPath;
    if (path != null) {
      try {
        final f = File(path);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
    super.dispose();
  }

  Future<String> _ensureTempFile() async {
    if (_tempPath != null && File(_tempPath!).existsSync()) {
      return _tempPath!;
    }
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/mux_vnote_${widget.messageId}.${widget.ext}';
    await File(path).writeAsBytes(widget.videoBytes, flush: true);
    _tempPath = path;
    return path;
  }

  Future<void> _onTap() async {
    if (!_supportsInlineVideo) {
      try {
        final path = await _ensureTempFile();
        if (Platform.isLinux) {
          try {
            await Process.start('mpv', [path], mode: ProcessStartMode.detached);
          } catch (_) {
            await Process.start(
              'xdg-open',
              [path],
              mode: ProcessStartMode.detached,
            );
          }
        } else if (Platform.isWindows) {
          await Process.start(
            'cmd',
            ['/c', 'start', '', path],
            mode: ProcessStartMode.detached,
          );
        }
      } catch (_) {}
      return;
    }

    if (_controller == null) {
      setState(() => _loading = true);
      try {
        final path = await _ensureTempFile();
        final c = VideoPlayerController.file(File(path));
        await c.initialize();
        await c.setLooping(true);
        await c.play();
        if (!mounted) {
          await c.dispose();
          return;
        }
        setState(() {
          _controller = c;
          _loading = false;
          _playing = true;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() => _loading = false);
      }
      return;
    }

    final c = _controller!;
    if (c.value.isPlaying) {
      await c.pause();
      if (mounted) setState(() => _playing = false);
    } else {
      await c.play();
      if (mounted) setState(() => _playing = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    final accent =
        widget.accentColor ?? (widget.isMe ? MuxColors.accent : MuxColors.success);
    final dim = widget.size;

    return GestureDetector(
      onTap: _onTap,
      child: SizedBox(
        width: dim,
        height: dim,
        child: Stack(
          alignment: Alignment.center,
          children: [
            ClipOval(
              child: Container(
                width: dim,
                height: dim,
                color: MuxColors.bg,
                child: (c != null && c.value.isInitialized)
                    ? FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox(
                          width: c.value.size.width,
                          height: c.value.size.height,
                          child: VideoPlayer(c),
                        ),
                      )
                    : Center(
                        child: _loading
                            ? const CircularProgressIndicator(strokeWidth: 2)
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.play_circle_fill_rounded,
                                    size: 56,
                                    color: accent,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    _supportsInlineVideo
                                        ? 'Кружочек'
                                        : 'Открыть видео',
                                    style: const TextStyle(
                                      color: MuxColors.textMuted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                      ),
              ),
            ),
            IgnorePointer(
              child: Container(
                width: dim,
                height: dim,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: accent.withValues(alpha: 0.7),
                    width: 2.5,
                  ),
                ),
              ),
            ),
            if (widget.durationMs > 0)
              Positioned(
                bottom: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    formatDurationMs(widget.durationMs),
                    style: const TextStyle(
                      color: MuxColors.textPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            if (c != null && !_playing)
              Icon(
                Icons.play_arrow_rounded,
                size: 48,
                color: Colors.white.withValues(alpha: 0.85),
              ),
          ],
        ),
      ),
    );
  }
}
