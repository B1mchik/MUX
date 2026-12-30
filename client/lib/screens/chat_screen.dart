import 'package:flutter/material.dart';

import '../models/chat_message.dart';
import '../models/user_info.dart';
import '../theme/app_theme.dart';
import '../widgets/message_bubble.dart';

class ChatScreen extends StatefulWidget {
  final UserInfo peer;
  final String me;
  final List<ChatMessage> messages;
  final bool isPeerOnline;
  final bool showBackButton;
  final bool isEncrypted;
  final String badgeLabel;
  final VoidCallback? onBadgeTap;
  final VoidCallback? onBack;
  final void Function(String text) onSend;

  const ChatScreen({
    super.key,
    required this.peer,
    required this.me,
    required this.messages,
    required this.isPeerOnline,
    required this.onSend,
    this.showBackButton = false,
    this.isEncrypted = false,
    this.badgeLabel = 'PLAINTEXT',
    this.onBadgeTap,
    this.onBack,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _textCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _focusNode = FocusNode();
  bool _hasText = false;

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
      _scrollToBottom(jump: true);
    } else if (widget.messages.length != oldWidget.messages.length) {
      _scrollToBottom(jump: false);
    }
  }

  @override
  void dispose() {
    _textCtrl.removeListener(_onTextChanged);
    _textCtrl.dispose();
    _scrollCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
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

  void _handleSend() {
    final text = _textCtrl.text.trim();
    if (text.isEmpty) return;

    widget.onSend(text);
    _textCtrl.clear();
    // Keep keyboard focus for fast desktop typing (like Telegram)
    _focusNode.requestFocus();
  }

  void _showStage5Hint(String label) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: MuxColors.surfaceElevated,
          content: Text(
            '$label подключим на Этапе 5',
            style: const TextStyle(color: MuxColors.textPrimary),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  String _initial(String name) =>
      name.isEmpty ? '?' : name[0].toUpperCase();

  @override
  Widget build(BuildContext context) {
    final badgeColor =
        widget.isEncrypted ? MuxColors.success : MuxColors.warning;

    return Column(
      children: [
        // Top header bar
        Container(
          height: 58,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: const BoxDecoration(
            color: MuxColors.surface,
            border: Border(bottom: BorderSide(color: MuxColors.border)),
          ),
          child: Row(
            children: [
              if (widget.showBackButton) ...[
                IconButton(
                  onPressed: widget.onBack,
                  icon: const Icon(Icons.arrow_back_rounded),
                  color: MuxColors.textPrimary,
                ),
                const SizedBox(width: 4),
              ],
              CircleAvatar(
                radius: 18,
                backgroundColor: MuxColors.accent.withValues(alpha: 0.18),
                child: Text(
                  _initial(widget.peer.user),
                  style: const TextStyle(
                    color: MuxColors.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.peer.user,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: MuxColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      widget.isPeerOnline ? 'онлайн' : 'оффлайн',
                      style: TextStyle(
                        color: widget.isPeerOnline
                            ? MuxColors.success
                            : MuxColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              // Clickable encryption status pill (opens SHA-512 fingerprint)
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

        // Messages list
        Expanded(
          child: widget.messages.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 36,
                        color: MuxColors.textMuted,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Напиши первое сообщение для ${widget.peer.user}',
                        style: const TextStyle(
                          color: MuxColors.textMuted,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  itemCount: widget.messages.length,
                  itemBuilder: (context, i) {
                    final msg = widget.messages[i];
                    return MessageBubble(
                      key: ValueKey(msg.id),
                      message: msg,
                      isMe: msg.from == widget.me,
                    );
                  },
                ),
        ),

        // Composer bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: const BoxDecoration(
            color: MuxColors.surface,
            border: Border(top: BorderSide(color: MuxColors.border)),
          ),
          child: SafeArea(
            top: false,
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Картинка (Этап 5)',
                  onPressed: () => _showStage5Hint('Картинки'),
                  icon: const Icon(Icons.image_outlined),
                  color: MuxColors.textMuted,
                ),
                Expanded(
                  child: TextField(
                    controller: _textCtrl,
                    focusNode: _focusNode,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _handleSend(),
                    style: const TextStyle(
                      color: MuxColors.textPrimary,
                      fontSize: 14.5,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Сообщение...',
                      hintStyle: const TextStyle(color: MuxColors.textMuted),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      filled: true,
                      fillColor: MuxColors.surfaceElevated,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: const BorderSide(color: MuxColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: const BorderSide(color: MuxColors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: const BorderSide(
                          color: MuxColors.accent,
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
                    tooltip: _hasText ? 'Отправить' : 'Голосовое (Этап 5)',
                    onPressed: _hasText
                        ? _handleSend
                        : () => _showStage5Hint('Голосовые сообщения'),
                    style: IconButton.styleFrom(
                      backgroundColor: _hasText
                          ? MuxColors.accent
                          : Colors.transparent,
                      foregroundColor: _hasText
                          ? MuxColors.bg
                          : MuxColors.textMuted,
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
    );
  }
}
