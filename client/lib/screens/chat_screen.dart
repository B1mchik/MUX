import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../models/chat_message.dart';
import '../models/mux_settings.dart';
import '../models/user_info.dart';
import '../models/user_profile.dart';
import '../services/media_codec.dart';
import '../theme/app_theme.dart';
import '../widgets/chat_pattern_background.dart';
import '../widgets/hold_circle_overlay.dart';
import '../widgets/message_bubble.dart';
import '../widgets/profile_avatar.dart';
import 'circle_recorder_screen.dart';

class ChatScreen extends StatefulWidget {
  final UserInfo peer;
  final UserProfile peerProfile;
  final String me;
  final List<ChatMessage> messages;
  final bool isPeerOnline;
  final MuxSettings settings;
  final bool showBackButton;
  final bool isEncrypted;
  final String badgeLabel;
  final VoidCallback? onBadgeTap;
  final VoidCallback? onPeerTap;
  final VoidCallback? onBack;
  final void Function(String text) onSend;
  final void Function(Uint8List bytes, String name) onSendImage;
  final void Function(Uint8List bytes, int durationMs, String ext) onSendVoice;
  final void Function(Uint8List bytes, int durationMs, String ext)
      onSendVideoNote;

  const ChatScreen({
    super.key,
    required this.peer,
    required this.peerProfile,
    required this.me,
    required this.messages,
    required this.isPeerOnline,
    required this.settings,
    required this.onSend,
    required this.onSendImage,
    required this.onSendVoice,
    required this.onSendVideoNote,
    this.showBackButton = false,
    this.isEncrypted = false,
    this.badgeLabel = 'PLAINTEXT',
    this.onBadgeTap,
    this.onPeerTap,
    this.onBack,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _textCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _focusNode = FocusNode();
  final _recorder = AudioRecorder();
  final _holdCircleCtrl = HoldCircleController();

  bool _hasText = false;
  bool _isRecordingVoice = false;
  int _recMs = 0;
  Timer? _recTimer;
  String? _recPath;
  DateTime? _recStartedAt;

  bool _circleHoldActive = false;
  bool _circleLocked = false;
  bool _circleWillCancel = false;

  bool get _isMobile => Platform.isAndroid || Platform.isIOS;

  @override
  void initState() {
    super.initState();
    _textCtrl.addListener(_onTextChanged);
    _scrollToBottom(jump: true);
  }

  @override
  void didUpdateWidget(covariant ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.peer.user != oldWidget.peer.user) {
      if (_circleHoldActive) {
        _holdCircleCtrl.cancel();
        _circleHoldActive = false;
        _circleLocked = false;
        _circleWillCancel = false;
      }
      _scrollToBottom(jump: true);
    } else if (widget.messages.length != oldWidget.messages.length) {
      _scrollToBottom(jump: false);
    }
  }

  @override
  void dispose() {
    _recTimer?.cancel();
    _recorder.dispose();
    _deleteTempRec();
    _textCtrl.removeListener(_onTextChanged);
    _textCtrl.dispose();
    _scrollCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _deleteTempRec() {
    final path = _recPath;
    _recPath = null;
    if (path != null) {
      try {
        final f = File(path);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
  }

  void _onTextChanged() {
    final notEmpty = _textCtrl.text.trim().isNotEmpty;
    if (notEmpty != _hasText) {
      setState(() => _hasText = notEmpty);
    }
  }

  void _scrollToBottom({required bool jump}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      final target = _scrollCtrl.position.maxScrollExtent;
      if (jump) {
        _scrollCtrl.jumpTo(target);
      } else {
        _scrollCtrl.animateTo(
          target,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _toast(String text, {bool isError = false}) {
    if (!mounted) return;
    final t = widget.settings.theme;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: t.surfaceElevated,
          content: Text(
            text,
            style: TextStyle(color: isError ? MuxColors.error : t.textPrimary),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  void _handleSend() {
    final text = _textCtrl.text.trim();
    if (text.isEmpty) return;

    widget.onSend(text);
    _textCtrl.clear();
    _focusNode.requestFocus();
  }

  Future<void> _pickAndSendImage() async {
    if (!widget.isEncrypted) {
      _toast('Нет X448-ключа — отправка фото отменена', isError: true);
      return;
    }

    try {
      final files = await FilePicker.pickFiles(type: FileType.image);
      if (files.isEmpty) return;

      final file = files.first;
      final path = file.path;
      if (path == null) return;

      final bytes = await File(path).readAsBytes();
      if (bytes.isEmpty) return;

      if (bytes.length > MediaCodec.maxMediaBytes) {
        _toast('Файл слишком большой (максимум 8 МБ)', isError: true);
        return;
      }

      widget.onSendImage(bytes, file.name);
    } catch (e) {
      _toast('Ошибка выбора фото: $e', isError: true);
    }
  }

  Future<void> _openCircleRecorderScreen() async {
    if (!widget.isEncrypted) {
      _toast('Нет X448-ключа — запись кружочка отменена', isError: true);
      return;
    }

    final res = await Navigator.of(context).push<CircleVideoResult>(
      MaterialPageRoute(builder: (_) => const CircleRecorderScreen()),
    );
    if (!mounted || res == null) return;
    widget.onSendVideoNote(res.bytes, res.durationMs, res.ext);
  }

  void _onCircleHoldStart(LongPressStartDetails _) {
    if (!widget.isEncrypted) {
      _toast('Нет X448-ключа — запись кружочка отменена', isError: true);
      return;
    }
    if (!_isMobile) {
      _openCircleRecorderScreen();
      return;
    }
    setState(() {
      _circleHoldActive = true;
      _circleLocked = false;
      _circleWillCancel = false;
    });
  }

  void _onCircleHoldMove(LongPressMoveUpdateDetails details) {
    if (!_circleHoldActive || _circleLocked) return;
    final dx = details.localOffsetFromOrigin.dx;
    final dy = details.localOffsetFromOrigin.dy;

    if (dy < -65) {
      setState(() {
        _circleLocked = true;
        _circleWillCancel = false;
      });
    } else {
      final cancel = dx < -65;
      if (cancel != _circleWillCancel) {
        setState(() => _circleWillCancel = cancel);
      }
    }
  }

  void _onCircleHoldEnd(LongPressEndDetails _) {
    if (!_circleHoldActive || _circleLocked) return;
    if (_circleWillCancel) {
      _holdCircleCtrl.cancel();
    } else {
      _holdCircleCtrl.stopAndSend();
    }
  }

  void _onCircleHoldCancel() {
    if (!_circleHoldActive || _circleLocked) return;
    _holdCircleCtrl.cancel();
  }

  Future<void> _startRecordingVoice() async {
    if (!widget.isEncrypted) {
      _toast('Нет X448-ключа — запись ГС отменена', isError: true);
      return;
    }

    try {
      final allowed = await _recorder.hasPermission();
      if (!allowed) {
        _toast('Нет доступа к микрофону', isError: true);
        return;
      }

      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/mux_rec_${DateTime.now().microsecondsSinceEpoch}.wav';

      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: path,
      );

      _recPath = path;
      _recStartedAt = DateTime.now();
      _recTimer?.cancel();
      _recTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!mounted || _recStartedAt == null) return;
        setState(() {
          _recMs = DateTime.now().difference(_recStartedAt!).inMilliseconds;
        });
      });

      setState(() {
        _isRecordingVoice = true;
        _recMs = 0;
      });
    } catch (e) {
      _toast('Не удалось начать запись: $e', isError: true);
    }
  }

  Future<void> _cancelRecordingVoice() async {
    _recTimer?.cancel();
    _recTimer = null;
    try {
      await _recorder.stop();
    } catch (_) {}
    _deleteTempRec();
    if (!mounted) return;
    setState(() {
      _isRecordingVoice = false;
      _recMs = 0;
    });
  }

  Future<void> _stopAndSendRecordingVoice() async {
    _recTimer?.cancel();
    _recTimer = null;

    final elapsedMs = _recStartedAt != null
        ? DateTime.now().difference(_recStartedAt!).inMilliseconds
        : _recMs;

    String? stoppedPath;
    try {
      stoppedPath = await _recorder.stop();
    } catch (e) {
      _toast('Ошибка остановки записи: $e', isError: true);
    }

    final path = stoppedPath ?? _recPath;
    setState(() {
      _isRecordingVoice = false;
      _recMs = 0;
    });

    if (path == null || elapsedMs < 300) {
      _deleteTempRec();
      return;
    }

    try {
      final bytes = await File(path).readAsBytes();
      _deleteTempRec();
      if (bytes.isEmpty) return;
      if (bytes.length > MediaCodec.maxMediaBytes) {
        _toast('Голосовое слишком длинное (максимум 8 МБ)', isError: true);
        return;
      }
      widget.onSendVoice(bytes, elapsedMs, 'wav');
    } catch (e) {
      _deleteTempRec();
      _toast('Ошибка чтения аудио: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final t = s.theme;
    final badgeColor =
        widget.isEncrypted ? MuxColors.success : MuxColors.warning;
    final p = widget.peerProfile;
    final peerDisplayName = p.displayName.trim().isNotEmpty
        ? p.displayName.trim()
        : widget.peer.user;
    final peerSubtitle = p.statusText.trim().isNotEmpty
        ? p.statusText.trim()
        : (widget.isPeerOnline ? p.presenceLabel : 'оффлайн');

    return Stack(
      children: [
        Column(
          children: [
            Container(
              height: 60,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: t.surface,
                border: Border(bottom: BorderSide(color: t.border)),
              ),
              child: Row(
                children: [
                  if (widget.showBackButton) ...[
                    IconButton(
                      onPressed: widget.onBack,
                      icon: const Icon(Icons.arrow_back_rounded),
                      color: t.textPrimary,
                    ),
                    const SizedBox(width: 2),
                  ],
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: widget.onPeerTap,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        child: Row(
                          children: [
                            ProfileAvatar(
                              name: widget.peer.user,
                              profile: p,
                              radius: 19,
                              showPresenceDot: true,
                              dotColor: widget.isPeerOnline
                                  ? p.presenceColor
                                  : t.textMuted,
                              ringColor: t.surface,
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          peerDisplayName,
                                          overflow: TextOverflow.ellipsis,
                                          style: p.fontPreset.apply(
                                            TextStyle(
                                              color: t.textPrimary,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            preserveWeight: true,
                                          ),
                                        ),
                                      ),
                                      if (p.badge != ProfileBadge.none) ...[
                                        const SizedBox(width: 5),
                                        ProfileBadgeIcon(
                                          badge: p.badge,
                                          color: p.accentColor,
                                          size: 16,
                                        ),
                                      ],
                                      if (p.statusEmoji.isNotEmpty) ...[
                                        const SizedBox(width: 4),
                                        Text(
                                          p.statusEmoji,
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      ],
                                    ],
                                  ),
                                  Text(
                                    peerSubtitle,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: widget.isPeerOnline
                                          ? p.presenceColor
                                          : t.textMuted,
                                      fontSize: 12,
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
                  if (s.showCryptoBadge)
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: widget.onBadgeTap,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: badgeColor.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              widget.isEncrypted
                                  ? Icons.lock_rounded
                                  : Icons.lock_open_rounded,
                              size: 12,
                              color: badgeColor,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              widget.badgeLabel,
                              style: TextStyle(
                                color: badgeColor,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),

            Expanded(
              child: ChatPatternBackground(
                settings: s,
                child: widget.messages.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.chat_bubble_outline_rounded,
                              size: 36,
                              color: t.textMuted,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Напиши первое сообщение для $peerDisplayName',
                              style: TextStyle(
                                color: t.textMuted,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        itemCount: widget.messages.length,
                        itemBuilder: (context, i) {
                          final msg = widget.messages[i];
                          return MessageBubble(
                            key: ValueKey(msg.id),
                            message: msg,
                            isMe: msg.from == widget.me,
                            settings: s,
                            senderProfile: msg.from == widget.me ? null : p,
                            onSenderTap: widget.onPeerTap,
                          );
                        },
                      ),
              ),
            ),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              decoration: BoxDecoration(
                color: t.surface,
                border: Border(top: BorderSide(color: t.border)),
              ),
              child: SafeArea(
                top: false,
                child: _isRecordingVoice
                    ? Row(
                        children: [
                          IconButton(
                            tooltip: 'Отменить',
                            onPressed: _cancelRecordingVoice,
                            icon: const Icon(Icons.delete_outline_rounded),
                            color: MuxColors.error,
                          ),
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.circle,
                            size: 10,
                            color: MuxColors.error,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Запись ГС • ${formatDurationMs(_recMs)}',
                              style: TextStyle(
                                color: t.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Отправить ГС',
                            onPressed: _stopAndSendRecordingVoice,
                            style: IconButton.styleFrom(
                              backgroundColor: s.accent,
                              foregroundColor: t.bg,
                            ),
                            icon: const Icon(Icons.send_rounded, size: 20),
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          IconButton(
                            tooltip: 'Отправить фото',
                            visualDensity: VisualDensity.compact,
                            onPressed: _pickAndSendImage,
                            icon: const Icon(Icons.image_outlined, size: 22),
                            color: t.textMuted,
                          ),
                          Tooltip(
                            message: _isMobile
                                ? 'Удерживай для кружочка (← отмена, ↑ замок)'
                                : 'Кружочек',
                            child: GestureDetector(
                              onTap: _openCircleRecorderScreen,
                              onLongPressStart: _onCircleHoldStart,
                              onLongPressMoveUpdate: _onCircleHoldMove,
                              onLongPressEnd: _onCircleHoldEnd,
                              onLongPressCancel: _onCircleHoldCancel,
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _circleHoldActive
                                      ? s.accent.withValues(alpha: 0.22)
                                      : Colors.transparent,
                                ),
                                child: Icon(
                                  Icons.videocam_outlined,
                                  size: 23,
                                  color: _circleHoldActive
                                      ? s.accent
                                      : t.textMuted,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          Expanded(
                            child: TextField(
                              controller: _textCtrl,
                              focusNode: _focusNode,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _handleSend(),
                              style: s.font.apply(
                                TextStyle(
                                  color: t.textPrimary,
                                  fontSize: s.fontSize,
                                ),
                              ),
                              decoration: InputDecoration(
                                hintText: 'Сообщение...',
                                hintStyle: TextStyle(color: t.textMuted),
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                filled: true,
                                fillColor: t.surfaceElevated,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(20),
                                  borderSide: BorderSide(color: t.border),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(20),
                                  borderSide: BorderSide(color: t.border),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(20),
                                  borderSide: BorderSide(
                                    color: s.accent,
                                    width: 1.2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          AnimatedScale(
                            scale: _hasText ? 1.0 : 0.94,
                            duration: const Duration(milliseconds: 140),
                            child: IconButton(
                              tooltip: _hasText
                                  ? 'Отправить'
                                  : 'Записать голосовое',
                              onPressed: _hasText
                                  ? _handleSend
                                  : _startRecordingVoice,
                              style: IconButton.styleFrom(
                                backgroundColor: _hasText
                                    ? s.accent
                                    : Colors.transparent,
                                foregroundColor:
                                    _hasText ? t.bg : t.textMuted,
                              ),
                              icon: Icon(
                                _hasText
                                    ? Icons.send_rounded
                                    : Icons.mic_none_rounded,
                                size: 20,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),

        if (_circleHoldActive)
          Positioned.fill(
            child: HoldCircleOverlay(
              controller: _holdCircleCtrl,
              locked: _circleLocked,
              willCancel: _circleWillCancel,
              accent: s.accent,
              onRecorded: (res) {
                if (!mounted) return;
                setState(() {
                  _circleHoldActive = false;
                  _circleLocked = false;
                  _circleWillCancel = false;
                });
                widget.onSendVideoNote(res.bytes, res.durationMs, res.ext);
              },
              onCancelled: () {
                if (!mounted) return;
                setState(() {
                  _circleHoldActive = false;
                  _circleLocked = false;
                  _circleWillCancel = false;
                });
              },
              onError: (msg) => _toast(msg, isError: true),
            ),
          ),
      ],
    );
  }
}
