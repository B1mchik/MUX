import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../services/media_codec.dart';
import '../theme/app_theme.dart';

class CircleVideoResult {
  final Uint8List bytes;
  final int durationMs;
  final String ext;

  const CircleVideoResult({
    required this.bytes,
    required this.durationMs,
    required this.ext,
  });
}

class CircleRecorderScreen extends StatefulWidget {
  const CircleRecorderScreen({super.key});

  @override
  State<CircleRecorderScreen> createState() => _CircleRecorderScreenState();
}

class _CircleRecorderScreenState extends State<CircleRecorderScreen> {
  static const int _maxDurationMs = 30000; // Keep encrypted clip under 8 MiB

  bool get _supportsLiveCamera => Platform.isAndroid || Platform.isIOS;

  List<CameraDescription> _cameras = const [];
  int _camIndex = 0;
  CameraController? _ctrl;
  bool _initializing = true;
  bool _torchOn = false;
  bool _recording = false;
  int _elapsedMs = 0;
  DateTime? _startedAt;
  Timer? _timer;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (_supportsLiveCamera) {
      _initCameras();
    } else {
      _initializing = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _releaseControllerSync();
    super.dispose();
  }

  void _releaseControllerSync() {
    final c = _ctrl;
    _ctrl = null;
    if (c != null) {
      if (_torchOn) {
        c.setFlashMode(FlashMode.off).ignore();
      }
      c.dispose();
    }
  }

  Future<void> _initCameras() async {
    try {
      final list = await availableCameras();
      if (!mounted) return;
      if (list.isEmpty) {
        setState(() {
          _error = 'Камеры не найдены';
          _initializing = false;
        });
        return;
      }

      // Prefer front camera by default (like Telegram video notes)
      final frontIdx = list.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
      );
      _cameras = list;
      _camIndex = frontIdx >= 0 ? frontIdx : 0;
      await _openCamera(_camIndex);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Ошибка камеры: $e';
        _initializing = false;
      });
    }
  }

  Future<void> _openCamera(int index) async {
    setState(() {
      _initializing = true;
      _error = null;
      _torchOn = false;
    });

    // Clear field BEFORE disposing so CameraPreview never draws a disposed controller
    final old = _ctrl;
    _ctrl = null;
    if (old != null) {
      try {
        await old.setFlashMode(FlashMode.off);
      } catch (_) {}
      await old.dispose();
    }

    final next = CameraController(
      _cameras[index],
      ResolutionPreset.medium,
      enableAudio: true,
    );

    try {
      await next.initialize();
      await next.setFlashMode(FlashMode.off);
      if (!mounted) {
        await next.dispose();
        return;
      }
      setState(() {
        _ctrl = next;
        _camIndex = index;
        _initializing = false;
      });
    } catch (e) {
      await next.dispose();
      if (!mounted) return;
      setState(() {
        _error = 'Не удалось открыть камеру: $e';
        _initializing = false;
      });
    }
  }

  bool get _isBackCamera =>
      _cameras.isNotEmpty &&
      _cameras[_camIndex].lensDirection == CameraLensDirection.back;

  Future<void> _switchCamera() async {
    if (_recording || _cameras.length < 2) return;
    final nextIdx = (_camIndex + 1) % _cameras.length;
    await _openCamera(nextIdx);
  }

  Future<void> _toggleTorch() async {
    final c = _ctrl;
    if (c == null || !_isBackCamera) return;
    final target = !_torchOn;
    try {
      await c.setFlashMode(target ? FlashMode.torch : FlashMode.off);
      if (!mounted) return;
      setState(() => _torchOn = target);
    } catch (e) {
      _showToast('Фонарик недоступен: $e');
    }
  }

  Future<void> _toggleRecord() async {
    final c = _ctrl;
    if (c == null || !c.value.isInitialized) return;

    if (!_recording) {
      try {
        await c.startVideoRecording();
        _startedAt = DateTime.now();
        _elapsedMs = 0;
        _timer?.cancel();
        _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
          if (!mounted || _startedAt == null) return;
          final ms = DateTime.now().difference(_startedAt!).inMilliseconds;
          setState(() => _elapsedMs = ms);
          if (ms >= _maxDurationMs) {
            _stopAndReturn();
          }
        });
        setState(() => _recording = true);
      } catch (e) {
        _showToast('Не удалось начать запись: $e');
      }
    } else {
      await _stopAndReturn();
    }
  }

  Future<void> _stopAndReturn() async {
    _timer?.cancel();
    _timer = null;
    final c = _ctrl;
    if (c == null || !_recording) return;

    final elapsedMs = _startedAt != null
        ? DateTime.now().difference(_startedAt!).inMilliseconds
        : _elapsedMs;

    setState(() => _recording = false);

    try {
      final file = await c.stopVideoRecording();
      if (_torchOn) {
        try {
          await c.setFlashMode(FlashMode.off);
        } catch (_) {}
      }

      final bytes = await File(file.path).readAsBytes();
      try {
        await File(file.path).delete();
      } catch (_) {}

      if (elapsedMs < 300 || bytes.isEmpty) return;
      if (bytes.length > MediaCodec.maxMediaBytes) {
        _showToast('Кружочек превысил 8 МБ — запиши короче');
        return;
      }
      if (!mounted) return;
      Navigator.of(context).pop(
        CircleVideoResult(bytes: bytes, durationMs: elapsedMs, ext: 'mp4'),
      );
    } catch (e) {
      _showToast('Ошибка остановки записи: $e');
    }
  }

  Future<void> _pickVideoFileFallback() async {
    try {
      final files = await FilePicker.pickFiles(type: FileType.video);
      if (files.isEmpty) return;

      final file = files.first;
      final path = file.path;
      if (path == null) return;

      final bytes = await File(path).readAsBytes();
      if (bytes.isEmpty) return;
      if (bytes.length > MediaCodec.maxMediaBytes) {
        _showToast('Видео больше 8 МБ — выбери файл поменьше');
        return;
      }

      final name = file.name;
      final ext = name.contains('.') ? name.split('.').last.toLowerCase() : 'mp4';
      if (!mounted) return;
      Navigator.of(context).pop(
        CircleVideoResult(bytes: bytes, durationMs: 0, ext: ext),
      );
    } catch (e) {
      _showToast('Ошибка выбора видео: $e');
    }
  }

  void _showToast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: MuxColors.surfaceElevated,
          content: Text(msg, style: const TextStyle(color: MuxColors.error)),
        ),
      );
  }

  String _lensLabel(CameraDescription cam) {
    return switch (cam.lensDirection) {
      CameraLensDirection.front => 'Передняя',
      CameraLensDirection.back => 'Задняя',
      CameraLensDirection.external => 'Внешняя',
    };
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_elapsedMs / _maxDurationMs).clamp(0.0, 1.0);
    final ctrl = _ctrl;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: MuxColors.textPrimary,
        title: const Text('Кружочек'),
        actions: [
          if (_supportsLiveCamera && _cameras.length > 1)
            PopupMenuButton<int>(
              tooltip: 'Выбрать камеру',
              enabled: !_recording,
              color: MuxColors.surface,
              icon: const Icon(Icons.switch_video_outlined),
              onSelected: _openCamera,
              itemBuilder: (_) => [
                for (var i = 0; i < _cameras.length; i++)
                  PopupMenuItem(
                    value: i,
                    child: Text(
                      '${_lensLabel(_cameras[i])} #${i + 1}',
                      style: TextStyle(
                        color: i == _camIndex
                            ? MuxColors.accent
                            : MuxColors.textPrimary,
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
      body: Center(
        child: !_supportsLiveCamera
            ? Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 180,
                      height: 180,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: MuxColors.surface,
                        border: Border.all(
                          color: MuxColors.accent.withValues(alpha: 0.45),
                          width: 2,
                        ),
                      ),
                      child: const Icon(
                        Icons.videocam_outlined,
                        size: 56,
                        color: MuxColors.accent,
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Text(
                      'Живая камера, переключение и фонарик работают на Android.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: MuxColors.textPrimary,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'На десктопе можно выбрать короткое видео (до 8 МБ) и отправить его как зашифрованный кружочек.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: MuxColors.textMuted,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 22),
                    FilledButton.icon(
                      onPressed: _pickVideoFileFallback,
                      icon: const Icon(Icons.video_file_outlined),
                      label: const Text('Выбрать видео (.mp4)'),
                    ),
                  ],
                ),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 292,
                    height: 292,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 292,
                          height: 292,
                          child: CircularProgressIndicator(
                            value: _recording ? progress : 1.0,
                            strokeWidth: 4,
                            backgroundColor:
                                MuxColors.border.withValues(alpha: 0.4),
                            color: _recording
                                ? MuxColors.error
                                : MuxColors.accent.withValues(alpha: 0.4),
                          ),
                        ),
                        ClipOval(
                          child: SizedBox(
                            width: 276,
                            height: 276,
                            child: _initializing
                                ? const ColoredBox(
                                    color: MuxColors.surface,
                                    child: Center(
                                      child: CircularProgressIndicator(),
                                    ),
                                  )
                                : (_error != null || ctrl == null)
                                    ? ColoredBox(
                                        color: MuxColors.surface,
                                        child: Center(
                                          child: Padding(
                                            padding: const EdgeInsets.all(20),
                                            child: Text(
                                              _error ?? 'Камера недоступна',
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                color: MuxColors.error,
                                              ),
                                            ),
                                          ),
                                        ),
                                      )
                                    : FittedBox(
                                        fit: BoxFit.cover,
                                        child: SizedBox(
                                          width: 100,
                                          height: 100 * ctrl.value.aspectRatio,
                                          child: CameraPreview(ctrl),
                                        ),
                                      ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _recording
                        ? formatDurationMs(_elapsedMs)
                        : (_cameras.isNotEmpty
                            ? _lensLabel(_cameras[_camIndex])
                            : ''),
                    style: TextStyle(
                      color:
                          _recording ? MuxColors.error : MuxColors.textMuted,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 28),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton.filledTonal(
                        tooltip: _isBackCamera
                            ? 'Фонарик'
                            : 'Фонарик доступен на задней камере',
                        onPressed: _isBackCamera ? _toggleTorch : null,
                        style: IconButton.styleFrom(
                          fixedSize: const Size(52, 52),
                          backgroundColor: _torchOn
                              ? MuxColors.warning.withValues(alpha: 0.25)
                              : MuxColors.surfaceElevated,
                          foregroundColor: _torchOn
                              ? MuxColors.warning
                              : MuxColors.textPrimary,
                        ),
                        icon: Icon(
                          _torchOn
                              ? Icons.flash_on_rounded
                              : Icons.flash_off_rounded,
                        ),
                      ),
                      const SizedBox(width: 28),
                      GestureDetector(
                        onTap: _toggleRecord,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 74,
                          height: 74,
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _recording
                                  ? MuxColors.error
                                  : MuxColors.textPrimary,
                              width: 3.5,
                            ),
                          ),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            decoration: BoxDecoration(
                              color: MuxColors.error,
                              borderRadius: BorderRadius.circular(
                                _recording ? 10 : 32,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 28),
                      IconButton.filledTonal(
                        tooltip: 'Сменить камеру',
                        onPressed: (!_recording && _cameras.length > 1)
                            ? _switchCamera
                            : null,
                        style: IconButton.styleFrom(
                          fixedSize: const Size(52, 52),
                          backgroundColor: MuxColors.surfaceElevated,
                          foregroundColor: MuxColors.textPrimary,
                        ),
                        icon: const Icon(Icons.cameraswitch_rounded),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}
