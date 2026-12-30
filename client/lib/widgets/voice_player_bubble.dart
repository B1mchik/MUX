import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../services/media_codec.dart';
import '../theme/app_theme.dart';

class VoicePlayerBubble extends StatefulWidget {
  final String messageId;
  final Uint8List audioBytes;
  final int initialDurationMs;
  final String ext;
  final bool isMe;
  final Color? accentColor;
  final Color? mutedColor;

  const VoicePlayerBubble({
    super.key,
    required this.messageId,
    required this.audioBytes,
    required this.initialDurationMs,
    this.ext = 'wav',
    required this.isMe,
    this.accentColor,
    this.mutedColor,
  });

  @override
  State<VoicePlayerBubble> createState() => _VoicePlayerBubbleState();
}

class _VoicePlayerBubbleState extends State<VoicePlayerBubble> {
  final _player = AudioPlayer();
  String? _tempPath;
  bool _playing = false;
  Duration _position = Duration.zero;
  late Duration _duration;

  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;

  @override
  void initState() {
    super.initState();
    _duration = Duration(milliseconds: widget.initialDurationMs);

    _stateSub = _player.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      setState(() {
        _playing = state == PlayerState.playing;
        if (state == PlayerState.completed) _position = Duration.zero;
      });
    });

    _posSub = _player.onPositionChanged.listen((pos) {
      if (!mounted) return;
      setState(() => _position = pos);
    });

    _durSub = _player.onDurationChanged.listen((dur) {
      if (!mounted || dur.inMilliseconds <= 0) return;
      setState(() => _duration = dur);
    });
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _player.dispose();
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
    final path = '${dir.path}/mux_voice_${widget.messageId}.${widget.ext}';
    await File(path).writeAsBytes(widget.audioBytes, flush: true);
    _tempPath = path;
    return path;
  }

  Future<void> _toggle() async {
    try {
      if (_playing) {
        await _player.pause();
      } else {
        final path = await _ensureTempFile();
        await _player.play(DeviceFileSource(path));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: MuxColors.surfaceElevated,
            content: Text(
              'Ошибка аудио: $e',
              style: const TextStyle(color: MuxColors.error),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxMs = math.max(1, _duration.inMilliseconds).toDouble();
    final curMs = _position.inMilliseconds.clamp(0, maxMs.toInt()).toDouble();
    final accent =
        widget.accentColor ?? (widget.isMe ? MuxColors.accent : MuxColors.success);
    final muted = widget.mutedColor ?? MuxColors.textMuted;

    return SizedBox(
      width: 240,
      child: Row(
        children: [
          IconButton(
            onPressed: _toggle,
            style: IconButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: MuxColors.bg,
              fixedSize: const Size(38, 38),
              padding: EdgeInsets.zero,
            ),
            icon: Icon(
              _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: 22,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 12,
                    ),
                    activeTrackColor: accent,
                    inactiveTrackColor: MuxColors.border,
                    thumbColor: accent,
                  ),
                  child: Slider(
                    value: curMs,
                    max: maxMs,
                    onChanged: (v) async {
                      await _player.seek(Duration(milliseconds: v.round()));
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    formatDurationMs(
                      _playing ? curMs.round() : _duration.inMilliseconds,
                    ),
                    style: TextStyle(color: muted, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
