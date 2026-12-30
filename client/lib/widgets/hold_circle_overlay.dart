import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../screens/circle_recorder_screen.dart';
import '../services/media_codec.dart';
import '../theme/app_theme.dart';

class HoldCircleController {
  Future<void> Function()? _stopAndSend;
  Future<void> Function()? _cancel;

  Future<void> stopAndSend() async => await _stopAndSend?.call();
  Future<void> cancel() async => await _cancel?.call();
}

/// Telegram-style floating hold-to-record round video overlay.
/// Drag left -> cancel, drag up -> lock hands-free (switch cam + torch), release -> send.
class HoldCircleOverlay extends StatefulWidget {
  final HoldCircleController controller;
  final bool locked;
  final bool willCancel;
  final Color accent;
  final void Function(CircleVideoResult result) onRecorded;
  final VoidCallback onCancelled;
  final void Function(String message) onError;

  const HoldCircleOverlay({
    super.key,
    required this.controller,
    required this.locked,
    required this.willCancel,
    required this.accent,
    required this.onRecorded,
    required this.onCancelled,
    required this.onError,
  });

  @override
  State<HoldCircleOverlay> createState() => _HoldCircleOverlayState();
}

class _HoldCircleOverlayState extends State<HoldCircleOverlay> {
  static const int _maxDurationMs = 30000;

  List<CameraDescription> _cameras = const [];
  int _camIndex = 0;
  CameraController? _cam;
  bool _recording = false;
  bool _torchOn = false;
  bool _finishing = false;
  int _elapsedMs = 0;
  DateTime? _startedAt;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    widget.controller._stopAndSend = _stopAndSend;
    widget.controller._cancel = _cancel;
    _boot();
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.controller._stopAndSend = null;
    widget.controller._cancel = null;
    final c = _cam;
    _cam = null;
    if (c != null) {
      if (_torchOn) c.setFlashMode(FlashMode.off).ignore();
      c.dispose();
    }
    super.dispose();
  }

  bool get _isBack =>
      _cameras.isNotEmpty &&
      _cameras[_camIndex].lensDirection == CameraLensDirection.back;

  Future<void> _boot() async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      widget.onError('Живое удержание камеры доступно на Android');
      widget.onCancelled();
      return;
    }

    try {
      final list = await availableCameras();
      if (!mounted) return;
      if (list.isEmpty) {
        widget.onError('Камеры не найдены');
        widget.onCancelled();
        return;
      }
      final front = list.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
      );
      _cameras = list;
      _camIndex = front >= 0 ? front : 0;
      await _startOnCamera(_camIndex);
    } catch (e) {
      widget.onError('Ошибка камеры: $e');
      widget.onCancelled();
    }
  }

  Future<void> _startOnCamera(int idx) async {
    final old = _cam;
    _cam = null;
    if (old != null) {
      try {
        await old.setFlashMode(FlashMode.off);
      } catch (_) {}
      await old.dispose();
    }

    final next = CameraController(
      _cameras[idx],
      ResolutionPreset.medium,
      enableAudio: true,
    );

    try {
      await next.initialize();
      await next.setFlashMode(FlashMode.off);
      await next.startVideoRecording();
      if (!mounted) {
        await next.dispose();
        return;
      }
      _startedAt = DateTime.now();
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
        if (!mounted || _startedAt == null) return;
        final ms = DateTime.now().difference(_startedAt!).inMilliseconds;
        setState(() => _elapsedMs = ms);
        if (ms >= _maxDurationMs) _stopAndSend();
      });
      setState(() {
        _cam = next;
        _camIndex = idx;
        _recording = true;
        _torchOn = false;
      });
    } catch (e) {
      await next.dispose();
      widget.onError('Ошибка старта видео: $e');
      widget.onCancelled();
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _finishing) return;
    _timer?.cancel();
    final old = _cam;
    _cam = null;
    if (old != null) {
      try {
        await old.stopVideoRecording();
      } catch (_) {}
      try {
        await old.setFlashMode(FlashMode.off);
      } catch (_) {}
      await old.dispose();
    }
    final nextIdx = (_camIndex + 1) % _cameras.length;
    await _startOnCamera(nextIdx);
  }

  Future<void> _toggleTorch() async {
    final c = _cam;
    if (c == null || !_isBack) return;
    final target = !_torchOn;
    try {
      await c.setFlashMode(target ? FlashMode.torch : FlashMode.off);
      if (mounted) setState(() => _torchOn = target);
    } catch (e) {
      widget.onError('Фонарик недоступен: $e');
    }
  }

  Future<void> _cancel() async {
    if (_finishing) return;
    _finishing = true;
    _timer?.cancel();
    final c = _cam;
    if (c != null && _recording) {
      try {
        final f = await c.stopVideoRecording();
        await File(f.path).delete();
      } catch (_) {}
    }
    widget.onCancelled();
  }

  Future<void> _stopAndSend() async {
    if (_finishing) return;
    _finishing = true;
    _timer?.cancel();
    final c = _cam;
    if (c == null || !_recording) {
      widget.onCancelled();
      return;
    }

    final elapsedMs = _startedAt != null
        ? DateTime.now().difference(_startedAt!).inMilliseconds
        : _elapsedMs;

    try {
      final f = await c.stopVideoRecording();
      final bytes = await File(f.path).readAsBytes();
      try {
        await File(f.path).delete();
      } catch (_) {}

      if (elapsedMs < 300 || bytes.isEmpty) {
        widget.onCancelled();
        return;
      }
      if (bytes.length > MediaCodec.maxMediaBytes) {
        widget.onError('Кружочек превысил 8 МБ');
        widget.onCancelled();
        return;
      }
      widget.onRecorded(
        CircleVideoResult(bytes: bytes, durationMs: elapsedMs, ext: 'mp4'),
      );
    } catch (e) {
      widget.onError('Ошибка записи: $e');
      widget.onCancelled();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _cam;
    final progress = (_elapsedMs / _maxDurationMs).clamp(0.0, 1.0);
    final ringColor =
        widget.willCancel ? MuxColors.error : widget.accent;

    return ColoredBox(
      color: Colors.black.withValues(alpha: 0.65),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 276,
              height: 276,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 276,
                    height: 276,
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 4.5,
                      backgroundColor: Colors.white24,
                      color: ringColor,
                    ),
                  ),
                  ClipOval(
                    child: SizedBox(
                      width: 260,
                      height: 260,
                      child: (c != null && c.value.isInitialized)
                          ? FittedBox(
                              fit: BoxFit.cover,
                              child: SizedBox(
                                width: 100,
                                height: 100 * c.value.aspectRatio,
                                child: CameraPreview(c),
                              ),
                            )
                          : const ColoredBox(
                              color: MuxColors.surface,
                              child: Center(
                                child: CircularProgressIndicator(),
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                widget.willCancel
                    ? 'Отпусти, чтобы отменить'
                    : (widget.locked
                        ? 'Запись закреплена • ${formatDurationMs(_elapsedMs)}'
                        : '← Отмена   •   ↑ Замок   •   ${formatDurationMs(_elapsedMs)}'),
                style: TextStyle(
                  color: widget.willCancel ? MuxColors.error : Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (widget.locked) ...[
              const SizedBox(height: 22),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton.filledTonal(
                    onPressed: _cancel,
                    style: IconButton.styleFrom(
                      fixedSize: const Size(50, 50),
                      backgroundColor: MuxColors.error.withValues(alpha: 0.2),
                      foregroundColor: MuxColors.error,
                    ),
                    icon: const Icon(Icons.delete_outline_rounded),
                  ),
                  const SizedBox(width: 14),
                  IconButton.filledTonal(
                    onPressed: _isBack ? _toggleTorch : null,
                    style: IconButton.styleFrom(
                      fixedSize: const Size(50, 50),
                      backgroundColor: _torchOn
                          ? MuxColors.warning.withValues(alpha: 0.25)
                          : MuxColors.surfaceElevated,
                      foregroundColor: _torchOn
                          ? MuxColors.warning
                          : Colors.white,
                    ),
                    icon: Icon(
                      _torchOn
                          ? Icons.flash_on_rounded
                          : Icons.flash_off_rounded,
                    ),
                  ),
                  const SizedBox(width: 14),
                  IconButton.filledTonal(
                    onPressed: _cameras.length > 1 ? _switchCamera : null,
                    style: IconButton.styleFrom(
                      fixedSize: const Size(50, 50),
                      backgroundColor: MuxColors.surfaceElevated,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.cameraswitch_rounded),
                  ),
                  const SizedBox(width: 14),
                  IconButton.filled(
                    onPressed: _stopAndSend,
                    style: IconButton.styleFrom(
                      fixedSize: const Size(56, 56),
                      backgroundColor: widget.accent,
                      foregroundColor: MuxColors.bg,
                    ),
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
