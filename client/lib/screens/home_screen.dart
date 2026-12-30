import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/chat_folder.dart';
import '../models/chat_message.dart';
import '../models/user_info.dart';
import '../models/user_profile.dart';
import '../services/crypto_service.dart';
import '../services/ws_service.dart';
import '../theme/app_theme.dart';
import '../widgets/folder_dialog.dart';
import '../widgets/profile_dialog.dart';
import 'chat_screen.dart';

class HomeScreen extends StatefulWidget {
  final WsService ws;
  final CryptoService crypto;
  final String me;
  final List<UserInfo> initialUsers;
  final VoidCallback onLogout;

  const HomeScreen({
    super.key,
    required this.ws,
    required this.crypto,
    required this.me,
    required this.initialUsers,
    required this.onLogout,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const double _desktopBreakpoint = 700;
  static const double _collapsedWidth = 72;
  static const double _minExpandedWidth = 220;
  static const double _maxExpandedWidth = 420;
  static const double _snapCollapseThreshold = 160;

  late List<UserInfo> _onlineUsers;
  final Map<String, List<ChatMessage>> _conversations = {};
  final Map<String, int> _unread = {};

  final List<ChatFolder> _customFolders = [];
  String _activeFolderId = ChatFolder.all.id;
  UserProfile _myProfile = const UserProfile();

  double _sidebarWidth = 280;
  double _dragWidth = 280;
  bool _sidebarCollapsed = false;
  bool _isDragging = false;
  bool _hoveringSplitter = false;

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
      _handleIncoming(msg);
    });

    _errorsSub = widget.ws.errors.listen((reason) {
      if (!mounted) return;
      _showError(reason);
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

  void _showError(String reason) {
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
  }

  // Only show green E2EE lock for a real 56-byte X448 public key
  bool _hasValidX448Key(String pubkeyB64) {
    if (pubkeyB64.isEmpty) return false;
    try {
      return base64Decode(pubkeyB64).length == CryptoService.x448KeyLen;
    } catch (_) {
      return false;
    }
  }

  void _handleIncoming(ChatMessage msg) {
    final peer = msg.from == widget.me ? msg.to : msg.from;
    final senderPub = _peerInfo(msg.from).pubkey;

    String text;
    if (!_hasValidX448Key(senderPub)) {
      text = '⚠ Нет валидного X448-ключа отправителя';
    } else {
      try {
        final dec = widget.crypto.decryptBytes(
          envelopeB64: msg.payload,
          peerPubB64: senderPub,
          from: msg.from,
          to: msg.to,
        );
        text = dec.kind == MuxContentKind.text
            ? utf8.decode(dec.data)
            : '[Медиа подключим на Этапе 5]';
      } catch (e) {
        text = '⚠ Ошибка проверки/расшифровки ($e)';
      }
    }

    final clean = ChatMessage(
      id: msg.id,
      from: msg.from,
      to: msg.to,
      ts: msg.ts,
      payload: text,
    );

    setState(() {
      _conversations.putIfAbsent(peer, () => []).add(clean);
      if (_selectedPeer != peer) {
        _unread[peer] = (_unread[peer] ?? 0) + 1;
      }
    });
  }

  List<ChatFolder> get _allFolders => [
        ChatFolder.all,
        ChatFolder.direct,
        ChatFolder.groups,
        ..._customFolders,
      ];

  ChatFolder get _activeFolder => _allFolders.firstWhere(
        (f) => f.id == _activeFolderId,
        orElse: () => ChatFolder.all,
      );

  List<UserInfo> _allContacts() {
    final byName = <String, UserInfo>{};
    for (final u in _onlineUsers) {
      if (u.user != widget.me) byName[u.user] = u;
    }
    for (final peer in _conversations.keys) {
      byName.putIfAbsent(peer, () => UserInfo(user: peer, pubkey: ''));
    }
    return byName.values.toList();
  }

  List<UserInfo> _filteredContacts() {
    final folder = _activeFolder;
    return _allContacts()
        .where((c) => folder.matches(c.user, isGroup: false))
        .toList();
  }

  int _unreadForFolder(ChatFolder folder) {
    var total = 0;
    for (final c in _allContacts()) {
      if (folder.matches(c.user, isGroup: false)) {
        total += _unread[c.user] ?? 0;
      }
    }
    return total;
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
    final peerPub = _peerInfo(peer).pubkey;
    if (!_hasValidX448Key(peerPub)) {
      _showError('Нет валидного X448-ключа для $peer — отправка отменена');
      return;
    }

    final String envelope;
    try {
      envelope = widget.crypto.encryptText(
        text: text,
        peerPubB64: peerPub,
        from: widget.me,
        to: peer,
      );
    } catch (e) {
      _showError('Ошибка шифрования: $e');
      return;
    }

    final now = DateTime.now();
    final id = '${now.microsecondsSinceEpoch}';
    final ts = now.millisecondsSinceEpoch;

    // Show plaintext locally, send ONLY X448/AES-256-CTR/HMAC-SHA512 envelope
    setState(() {
      _conversations.putIfAbsent(peer, () => []).add(
            ChatMessage(
              id: id,
              from: widget.me,
              to: peer,
              ts: ts,
              payload: text,
            ),
          );
    });
    widget.ws.sendMessage(
      ChatMessage(
        id: id,
        from: widget.me,
        to: peer,
        ts: ts,
        payload: envelope,
      ),
    );
  }

  void _showFingerprint(UserInfo peer) {
    if (!_hasValidX448Key(peer.pubkey)) return;
    final String fp;
    try {
      fp = widget.crypto.fingerprint(peer.pubkey);
    } catch (e) {
      _showError('Не удалось вычислить fingerprint: $e');
      return;
    }

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MuxColors.surface,
        title: Text('E2EE • ${peer.user}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'X448 (224-bit) • HKDF-SHA512 • AES-256-CTR • HMAC-SHA512',
              style: TextStyle(color: MuxColors.textMuted, fontSize: 11.5),
            ),
            const SizedBox(height: 14),
            SelectableText(
              fp,
              style: const TextStyle(
                color: MuxColors.success,
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                fontFamily: 'monospace',
                height: 1.5,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'SHA-512 от обоих ключей (256 бит). Сверь у собеседника — защита от MITM.',
              style: TextStyle(color: MuxColors.textMuted, fontSize: 12),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Ок'),
          ),
        ],
      ),
    );
  }

  Future<void> _openProfileDialog() async {
    final updated = await showDialog<UserProfile>(
      context: context,
      builder: (_) => ProfileDialog(
        username: widget.me,
        initial: _myProfile,
      ),
    );
    if (updated != null && mounted) {
      setState(() => _myProfile = updated);
    }
  }

  Future<void> _openCreateFolderDialog() async {
    final chats = _allContacts().map((c) => c.user).toList();
    final created = await showDialog<ChatFolder>(
      context: context,
      builder: (_) => FolderDialog(availableChats: chats),
    );
    if (created != null && mounted) {
      setState(() {
        _customFolders.add(created);
        _activeFolderId = created.id;
      });
    }
  }

  void _removeCustomFolder(ChatFolder folder) {
    if (folder.isSystem) return;
    setState(() {
      _customFolders.removeWhere((f) => f.id == folder.id);
      if (_activeFolderId == folder.id) {
        _activeFolderId = ChatFolder.all.id;
      }
    });
  }

  String _formatShortTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _initial(String name) =>
      name.isEmpty ? '?' : name[0].toUpperCase();

  String get _myDisplayName =>
      _myProfile.displayName.isNotEmpty ? _myProfile.displayName : widget.me;

  String get _myStatusLabel =>
      _myProfile.statusText.isNotEmpty
          ? _myProfile.statusText
          : (_connected ? _myProfile.presenceLabel : 'нет связи');

  Widget _buildMyAvatar({double radius = 16}) {
    final dotColor = _connected ? _myProfile.presenceColor : MuxColors.error;
    return Stack(
      children: [
        CircleAvatar(
          radius: radius,
          backgroundColor: _myProfile.avatarColor.withValues(alpha: 0.22),
          child: Text(
            _initial(_myDisplayName),
            style: TextStyle(
              color: _myProfile.avatarColor,
              fontSize: radius * 0.85,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
              border: Border.all(color: MuxColors.surface, width: 1.8),
            ),
          ),
        ),
      ],
    );
  }

  // Telegram Desktop vertical folder rail
  Widget _buildFolderRail() {
    final folders = _allFolders;
    return Container(
      width: 64,
      decoration: const BoxDecoration(
        color: MuxColors.bg,
        border: Border(right: BorderSide(color: MuxColors.border)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Tooltip(
            message: 'Профиль ($_myDisplayName)',
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _openProfileDialog,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: _buildMyAvatar(radius: 17),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Divider(
            height: 1,
            indent: 12,
            endIndent: 12,
            color: MuxColors.border,
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              children: [
                for (final folder in folders) _buildRailItem(folder),
                const SizedBox(height: 4),
                Tooltip(
                  message: 'Новая папка',
                  child: IconButton(
                    onPressed: _openCreateFolderDialog,
                    icon: const Icon(Icons.create_new_folder_outlined, size: 20),
                    color: MuxColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Tooltip(
            message: 'Выйти',
            child: IconButton(
              onPressed: widget.onLogout,
              icon: const Icon(Icons.logout_rounded, size: 20),
              color: MuxColors.textMuted,
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildRailItem(ChatFolder folder) {
    final active = folder.id == _activeFolderId;
    final unread = _unreadForFolder(folder);

    return Tooltip(
      message: folder.isSystem
          ? folder.name
          : '${folder.name} (ПКМ — удалить)',
      child: GestureDetector(
        onSecondaryTap: folder.isSystem
            ? null
            : () => _removeCustomFolder(folder),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _activeFolderId = folder.id),
          onLongPress: folder.isSystem
              ? null
              : () => _removeCustomFolder(folder),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
            decoration: BoxDecoration(
              color: active
                  ? MuxColors.accent.withValues(alpha: 0.16)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(
                      folder.icon,
                      size: 20,
                      color: active ? MuxColors.accent : MuxColors.textMuted,
                    ),
                    if (unread > 0)
                      Positioned(
                        right: -8,
                        top: -5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: MuxColors.accent,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '$unread',
                            style: const TextStyle(
                              color: MuxColors.bg,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  folder.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: active ? MuxColors.accent : MuxColors.textMuted,
                    fontSize: 10,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Mobile horizontal folder tabs
  Widget _buildFolderBar() {
    final folders = _allFolders;
    return Container(
      height: 44,
      decoration: const BoxDecoration(
        color: MuxColors.surface,
        border: Border(bottom: BorderSide(color: MuxColors.border)),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        children: [
          for (final folder in folders)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: GestureDetector(
                onLongPress: folder.isSystem
                    ? null
                    : () => _removeCustomFolder(folder),
                child: ChoiceChip(
                  label: Text(folder.name),
                  selected: folder.id == _activeFolderId,
                  onSelected: (_) =>
                      setState(() => _activeFolderId = folder.id),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: MuxColors.surfaceElevated,
                  selectedColor: MuxColors.accent.withValues(alpha: 0.2),
                  side: BorderSide(
                    color: folder.id == _activeFolderId
                        ? MuxColors.accent.withValues(alpha: 0.5)
                        : MuxColors.border,
                  ),
                  labelStyle: TextStyle(
                    color: folder.id == _activeFolderId
                        ? MuxColors.accent
                        : MuxColors.textMuted,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          IconButton(
            tooltip: 'Новая папка',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: _openCreateFolderDialog,
            icon: const Icon(Icons.add_rounded, size: 18),
            color: MuxColors.textMuted,
          ),
        ],
      ),
    );
  }

  // Draggable resize handle between sidebar and chat
  Widget _buildSplitter() {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeLeftRight,
      onEnter: (_) => setState(() => _hoveringSplitter = true),
      onExit: (_) => setState(() => _hoveringSplitter = false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) {
          setState(() {
            _isDragging = true;
            _dragWidth = _sidebarCollapsed ? _collapsedWidth : _sidebarWidth;
          });
        },
        onHorizontalDragUpdate: (details) {
          setState(() {
            _dragWidth = (_dragWidth + details.delta.dx)
                .clamp(_collapsedWidth, _maxExpandedWidth);
            if (_dragWidth < _snapCollapseThreshold) {
              _sidebarCollapsed = true;
            } else {
              _sidebarCollapsed = false;
              _sidebarWidth = _dragWidth.clamp(
                _minExpandedWidth,
                _maxExpandedWidth,
              );
            }
          });
        },
        onHorizontalDragEnd: (_) => setState(() => _isDragging = false),
        child: SizedBox(
          width: 6,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: (_hoveringSplitter || _isDragging) ? 2 : 1,
              color: (_hoveringSplitter || _isDragging)
                  ? MuxColors.accent.withValues(alpha: 0.7)
                  : MuxColors.border,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSidebar({required bool collapsed, required bool isDesktop}) {
    final contacts = _filteredContacts();

    return Container(
      color: MuxColors.surface,
      child: Column(
        children: [
          Container(
            height: 58,
            padding: EdgeInsets.symmetric(horizontal: collapsed ? 8 : 12),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: MuxColors.border)),
            ),
            child: collapsed
                ? Center(
                    child: Tooltip(
                      message: 'Развернуть панель',
                      child: IconButton(
                        onPressed: () =>
                            setState(() => _sidebarCollapsed = false),
                        icon: const Icon(Icons.menu_rounded),
                        color: MuxColors.textMuted,
                      ),
                    ),
                  )
                : Row(
                    children: [
                      if (!isDesktop) ...[
                        InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: _openProfileDialog,
                          child: _buildMyAvatar(radius: 16),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: _openProfileDialog,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _myDisplayName,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: MuxColors.textPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                _myStatusLabel,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: MuxColors.textMuted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (isDesktop)
                        IconButton(
                          tooltip: 'Свернуть до иконок',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: () =>
                              setState(() => _sidebarCollapsed = true),
                          icon: const Icon(Icons.menu_open_rounded, size: 20),
                          color: MuxColors.textMuted,
                        )
                      else
                        IconButton(
                          tooltip: 'Выйти',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: widget.onLogout,
                          icon: const Icon(Icons.logout_rounded, size: 20),
                          color: MuxColors.textMuted,
                        ),
                    ],
                  ),
          ),

          if (!isDesktop) _buildFolderBar(),

          Expanded(
            child: contacts.isEmpty
                ? (collapsed
                    ? const SizedBox.shrink()
                    : Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(
                            _activeFolder.id == ChatFolder.groups.id
                                ? 'Группы добавим позже'
                                : 'В этой папке пока пусто',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: MuxColors.textMuted,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ))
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
                      final lastMsg = (history != null && history.isNotEmpty)
                          ? history.last
                          : null;
                      final unread = _unread[contact.user] ?? 0;

                      if (collapsed) {
                        return Tooltip(
                          message:
                              '${contact.user} (${online ? 'онлайн' : 'оффлайн'})',
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            decoration: BoxDecoration(
                              color: selected
                                  ? MuxColors.accent.withValues(alpha: 0.16)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => _openChat(contact.user),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                child: Center(
                                  child: Stack(
                                    clipBehavior: Clip.none,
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
                                      if (unread > 0)
                                        Positioned(
                                          right: -4,
                                          top: -4,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 5,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: MuxColors.accent,
                                              borderRadius:
                                                  BorderRadius.circular(9),
                                            ),
                                            child: Text(
                                              '$unread',
                                              style: const TextStyle(
                                                color: MuxColors.bg,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }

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

    final info = _peerInfo(peer);
    final validKey = _hasValidX448Key(info.pubkey);

    return ChatScreen(
      key: ValueKey(peer),
      peer: info,
      me: widget.me,
      messages: _conversations[peer] ?? const [],
      isPeerOnline: _isOnline(peer),
      isEncrypted: validKey,
      badgeLabel: validKey ? 'E2EE • X448' : 'PLAINTEXT',
      onBadgeTap: validKey ? () => _showFingerprint(info) : null,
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
            final currentWidth =
                _sidebarCollapsed ? _collapsedWidth : _sidebarWidth;

            return Row(
              children: [
                _buildFolderRail(),
                AnimatedContainer(
                  duration: _isDragging
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  width: currentWidth,
                  child: _buildSidebar(
                    collapsed: _sidebarCollapsed,
                    isDesktop: true,
                  ),
                ),
                _buildSplitter(),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: _buildChatArea(showBackButton: false),
                  ),
                ),
              ],
            );
          }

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
                    child: _buildSidebar(collapsed: false, isDesktop: false),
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
