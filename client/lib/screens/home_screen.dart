import 'dart:async';

import 'package:flutter/material.dart';

import '../models/chat_message.dart';
import '../models/user_info.dart';
import '../services/ws_service.dart';
import '../theme/app_theme.dart';
import 'chat_screen.dart';

class HomeScreen extends StatefulWidget {
  final WsService ws;
  final String me;
  final List<UserInfo> initialUsers;
  final VoidCallback onLogout;

  const HomeScreen({
    super.key,
    required this.ws,
    required this.me,
    required this.initialUsers,
    required this.onLogout,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const double _desktopBreakpoint = 640;

  late List<UserInfo> _onlineUsers;
  final Map<String, List<ChatMessage>> _conversations = {};
  final Map<String, int> _unread = {};

  String? _selectedPeer;
  bool _connected = true;

  StreamSubscription<List<UserInfo>>? _usersSub;
  StreamSubscription<ChatMessage>? _messagesSub;
  StreamSubscription<String>? _errorsSub;
  StreamSubscription<bool>? _connectedSub;

  @override
  void initState() {
    super.initState();
    _onlineUsers = List<UserInfo>.from(widget.initialUsers);

    _usersSub = widget.ws.users.listen((list) {
      if (!mounted) return;
      setState(() => _onlineUsers = list);
    });

    _messagesSub = widget.ws.messages.listen((msg) {
      if (!mounted) return;
      final peer = msg.from == widget.me ? msg.to : msg.from;
      setState(() {
        _conversations.putIfAbsent(peer, () => []).add(msg);
        if (_selectedPeer != peer) {
          _unread[peer] = (_unread[peer] ?? 0) + 1;
        }
      });
    });

    _errorsSub = widget.ws.errors.listen((reason) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: MuxColors.surfaceElevated,
            content: Text(
              reason,
              style: const TextStyle(color: MuxColors.error),
            ),
          ),
        );
    });

    _connectedSub = widget.ws.connected.listen((ok) {
      if (!mounted) return;
      setState(() => _connected = ok);
    });
  }

  @override
  void dispose() {
    _usersSub?.cancel();
    _messagesSub?.cancel();
    _errorsSub?.cancel();
    _connectedSub?.cancel();
    super.dispose();
  }

  List<UserInfo> _buildContactList() {
    final byName = <String, UserInfo>{};
    for (final u in _onlineUsers) {
      if (u.user != widget.me) byName[u.user] = u;
    }
    // Keep offline contacts visible if we already have history with them
    for (final peer in _conversations.keys) {
      byName.putIfAbsent(peer, () => UserInfo(user: peer, pubkey: ''));
    }
    return byName.values.toList();
  }

  bool _isOnline(String name) => _onlineUsers.any((u) => u.user == name);

  UserInfo _peerInfo(String name) => _onlineUsers.firstWhere(
        (u) => u.user == name,
        orElse: () => UserInfo(user: name, pubkey: ''),
      );

  void _openChat(String peer) {
    setState(() {
      _selectedPeer = peer;
      _unread[peer] = 0;
    });
  }

  void _sendMessage(String peer, String text) {
    final now = DateTime.now();
    final msg = ChatMessage(
      id: '${now.microsecondsSinceEpoch}',
      from: widget.me,
      to: peer,
      ts: now.millisecondsSinceEpoch,
      payload: text,
    );

    // Server doesn't echo back to sender, so append locally right away
    setState(() {
      _conversations.putIfAbsent(peer, () => []).add(msg);
    });
    widget.ws.sendMessage(msg);
  }

  String _formatShortTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _initial(String name) =>
      name.isEmpty ? '?' : name[0].toUpperCase();

  Widget _buildSidebar() {
    final contacts = _buildContactList();

    return Container(
      color: MuxColors.surface,
      child: Column(
        children: [
          Container(
            height: 58,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: MuxColors.border)),
            ),
            child: Row(
              children: [
                const Text(
                  'mux',
                  style: TextStyle(
                    color: MuxColors.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.circle,
                  size: 8,
                  color: _connected ? MuxColors.success : MuxColors.error,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    widget.me,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: MuxColors.textMuted,
                      fontSize: 13,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Выйти',
                  onPressed: widget.onLogout,
                  icon: const Icon(Icons.logout_rounded, size: 20),
                  color: MuxColors.textMuted,
                ),
              ],
            ),
          ),
          Expanded(
            child: contacts.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Пока никого нет онлайн.\nОткрой второе окно mux или websocat.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: MuxColors.textMuted,
                          fontSize: 13,
                          height: 1.45,
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    itemCount: contacts.length,
                    itemBuilder: (context, i) {
                      final contact = contacts[i];
                      final online = _isOnline(contact.user);
                      final selected = _selectedPeer == contact.user;
                      final history = _conversations[contact.user];
                      final lastMsg =
                          (history != null && history.isNotEmpty)
                              ? history.last
                              : null;
                      final unread = _unread[contact.user] ?? 0;

                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        margin: const EdgeInsets.symmetric(vertical: 2),
                        decoration: BoxDecoration(
                          color: selected
                              ? MuxColors.accent.withValues(alpha: 0.14)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _openChat(contact.user),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  Stack(
                                    children: [
                                      CircleAvatar(
                                        radius: 20,
                                        backgroundColor:
                                            MuxColors.surfaceElevated,
                                        child: Text(
                                          _initial(contact.user),
                                          style: const TextStyle(
                                            color: MuxColors.textPrimary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      Positioned(
                                        right: 0,
                                        bottom: 0,
                                        child: Container(
                                          width: 11,
                                          height: 11,
                                          decoration: BoxDecoration(
                                            color: online
                                                ? MuxColors.success
                                                : MuxColors.textMuted,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: MuxColors.surface,
                                              width: 2,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                contact.user,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: MuxColors.textPrimary,
                                                  fontSize: 14.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                            if (lastMsg != null)
                                              Text(
                                                _formatShortTime(
                                                  lastMsg.dateTime,
                                                ),
                                                style: const TextStyle(
                                                  color: MuxColors.textMuted,
                                                  fontSize: 11,
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                lastMsg?.payload ??
                                                    (online
                                                        ? 'онлайн'
                                                        : 'оффлайн'),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: MuxColors.textMuted,
                                                  fontSize: 12.5,
                                                ),
                                              ),
                                            ),
                                            if (unread > 0) ...[
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: MuxColors.accent,
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: Text(
                                                  '$unread',
                                                  style: const TextStyle(
                                                    color: MuxColors.bg,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatArea({required bool showBackButton}) {
    final peer = _selectedPeer;
    if (peer == null) {
      return const Center(
        child: Text(
          'Выбери чат слева',
          style: TextStyle(color: MuxColors.textMuted, fontSize: 14),
        ),
      );
    }

    return ChatScreen(
      key: ValueKey(peer),
      peer: _peerInfo(peer),
      me: widget.me,
      messages: _conversations[peer] ?? const [],
      isPeerOnline: _isOnline(peer),
      showBackButton: showBackButton,
      onBack: () => setState(() => _selectedPeer = null),
      onSend: (text) => _sendMessage(peer, text),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth >= _desktopBreakpoint;

          if (isDesktop) {
            return Row(
              children: [
                SizedBox(width: 280, child: _buildSidebar()),
                const VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: MuxColors.border,
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: _buildChatArea(showBackButton: false),
                  ),
                ),
              ],
            );
          }

          // Mobile / narrow window: Telegram-style slide transition
          return AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            transitionBuilder: (child, anim) {
              final curved = CurvedAnimation(
                parent: anim,
                curve: Curves.easeOutCubic,
              );
              final slide = Tween<Offset>(
                begin: const Offset(0.08, 0),
                end: Offset.zero,
              ).animate(curved);
              return FadeTransition(
                opacity: curved,
                child: SlideTransition(position: slide, child: child),
              );
            },
            child: _selectedPeer == null
                ? KeyedSubtree(
                    key: const ValueKey('sidebar'),
                    child: _buildSidebar(),
                  )
                : KeyedSubtree(
                    key: ValueKey('chat_${_selectedPeer!}'),
                    child: _buildChatArea(showBackButton: true),
                  ),
          );
        },
      ),
    );
  }
}
