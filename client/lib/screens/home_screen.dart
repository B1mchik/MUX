import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/chat_folder.dart';
import '../models/chat_message.dart';
import '../models/mux_settings.dart';
import '../models/user_info.dart';
import '../models/user_profile.dart';
import '../services/crypto_service.dart';
import '../services/media_codec.dart';
import '../services/profile_storage.dart';
import '../services/ws_service.dart';
import '../theme/app_theme.dart';
import '../widgets/folder_dialog.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/profile_dialog.dart';
import 'chat_screen.dart';
import 'profile_view_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  final WsService ws;
  final CryptoService crypto;
  final MuxSettings settings;
  final String me;
  final List<UserInfo> initialUsers;
  final VoidCallback onLogout;

  const HomeScreen({
    super.key,
    required this.ws,
    required this.crypto,
    required this.settings,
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
  final Map<String, UserProfile> _peerProfiles = {};
  final Map<String, ValueNotifier<UserProfile>> _profileNotifiers = {};
  final Map<String, List<ChatMessage>> _conversations = {};
  final Map<String, int> _unread = {};

  final List<ChatFolder> _customFolders = [];
  String _activeFolderId = ChatFolder.all.id;
  UserProfile _myProfile = const UserProfile();

  int _mobileTab = 0;

  double _sidebarWidth = 280;
  double _dragWidth = 280;
  bool _sidebarCollapsed = false;
  bool _isDragging = false;
  bool _hoveringSplitter = false;

  String? _selectedPeer;
  bool _connected = true;

  StreamSubscription<List<UserInfo>>? _usersSub;
  StreamSubscription<ChatMessage>? _messagesSub;
  StreamSubscription<ProfileUpdateEvent>? _profilesSub;
  StreamSubscription<String>? _errorsSub;
  StreamSubscription<bool>? _connectedSub;

  @override
  void initState() {
    super.initState();
    _onlineUsers = List<UserInfo>.from(widget.initialUsers);
    for (final u in _onlineUsers) {
      if (!u.profile.isDefault) {
        _setCachedProfile(u.user, u.profile);
      }
    }

    _restoreMyProfile();

    _usersSub = widget.ws.users.listen((list) {
      if (!mounted) return;
      setState(() {
        _onlineUsers = list;
        for (final u in list) {
          if (!u.profile.isDefault) {
            _setCachedProfile(u.user, u.profile);
          }
        }
      });
    });

    _profilesSub = widget.ws.profiles.listen((ev) {
      if (!mounted) return;
      setState(() {
        _setCachedProfile(ev.user, ev.profile);
        if (ev.user == widget.me) {
          _myProfile = ev.profile;
        }
      });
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
      if (ok && !_myProfile.isDefault) {
        widget.ws.updateProfile(_myProfile);
      }
    });
  }

  void _setCachedProfile(String user, UserProfile profile) {
    _peerProfiles[user] = profile;
    final notifier = _profileNotifiers[user];
    if (notifier != null) {
      notifier.value = profile;
    }
  }

  ValueNotifier<UserProfile> _profileNotifierFor(String user) {
    return _profileNotifiers.putIfAbsent(
      user,
      () => ValueNotifier<UserProfile>(_profileFor(user)),
    );
  }

  Future<void> _restoreMyProfile() async {
    final saved = await ProfileStorage.loadProfile(widget.me);
    if (!mounted) return;
    if (saved != null) {
      setState(() {
        _myProfile = saved;
        _setCachedProfile(widget.me, saved);
      });
      widget.ws.updateProfile(saved);
    }
  }

  @override
  void dispose() {
    _usersSub?.cancel();
    _messagesSub?.cancel();
    _profilesSub?.cancel();
    _errorsSub?.cancel();
    _connectedSub?.cancel();
    for (final n in _profileNotifiers.values) {
      n.dispose();
    }
    _profileNotifiers.clear();
    super.dispose();
  }

  void _showError(String reason) {
    final t = widget.settings.theme;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: t.surfaceElevated,
          content: Text(reason, style: const TextStyle(color: MuxColors.error)),
        ),
      );
  }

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

    ChatMessage clean;
    if (!_hasValidX448Key(senderPub)) {
      clean = ChatMessage(
        id: msg.id,
        from: msg.from,
        to: msg.to,
        ts: msg.ts,
        payload: '⚠ Нет валидного X448-ключа отправителя',
      );
    } else {
      try {
        final dec = widget.crypto.decryptBytes(
          envelopeB64: msg.payload,
          peerPubB64: senderPub,
          from: msg.from,
          to: msg.to,
        );
        switch (dec.kind) {
          case MuxContentKind.text:
            clean = ChatMessage(
              id: msg.id,
              from: msg.from,
              to: msg.to,
              ts: msg.ts,
              payload: utf8.decode(dec.data),
            );
          case MuxContentKind.image:
            final media = MediaCodec.decode(dec.data);
            clean = ChatMessage(
              id: msg.id,
              from: msg.from,
              to: msg.to,
              ts: msg.ts,
              payload: '',
              kind: MuxContentKind.image,
              mediaBytes: media.bytes,
              mediaName: media.meta['name'] as String?,
            );
          case MuxContentKind.voice:
            final media = MediaCodec.decode(dec.data);
            clean = ChatMessage(
              id: msg.id,
              from: msg.from,
              to: msg.to,
              ts: msg.ts,
              payload: '',
              kind: MuxContentKind.voice,
              mediaBytes: media.bytes,
              durationMs: media.meta['durationMs'] as int? ?? 0,
            );
          case MuxContentKind.videoNote:
            final media = MediaCodec.decode(dec.data);
            clean = ChatMessage(
              id: msg.id,
              from: msg.from,
              to: msg.to,
              ts: msg.ts,
              payload: '',
              kind: MuxContentKind.videoNote,
              mediaBytes: media.bytes,
              durationMs: media.meta['durationMs'] as int? ?? 0,
            );
        }
      } catch (e) {
        clean = ChatMessage(
          id: msg.id,
          from: msg.from,
          to: msg.to,
          ts: msg.ts,
          payload: '⚠ Ошибка проверки/расшифровки ($e)',
        );
      }
    }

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

  int get _totalUnread =>
      _unread.values.fold<int>(0, (sum, count) => sum + count);

  bool _isOnline(String name) => _onlineUsers.any((u) => u.user == name);

  UserInfo _peerInfo(String name) => _onlineUsers.firstWhere(
        (u) => u.user == name,
        orElse: () => UserInfo(user: name, pubkey: ''),
      );

  UserProfile _profileFor(String name) {
    if (name == widget.me) return _myProfile;
    final cached = _peerProfiles[name];
    if (cached != null) return cached;
    return _peerInfo(name).profile;
  }

  void _openChat(String peer) {
    setState(() {
      _selectedPeer = peer;
      _unread[peer] = 0;
      _mobileTab = 0;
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

  void _sendMedia({
    required String peer,
    required MuxContentKind kind,
    required Map<String, dynamic> meta,
    required Uint8List bytes,
    String? mediaName,
    int? durationMs,
  }) {
    final peerPub = _peerInfo(peer).pubkey;
    if (!_hasValidX448Key(peerPub)) {
      _showError('Нет валидного X448-ключа для $peer — отправка отменена');
      return;
    }

    final String envelope;
    try {
      final packed = MediaCodec.encode(meta: meta, bytes: bytes);
      envelope = widget.crypto.encryptBytes(
        kind: kind,
        data: packed,
        peerPubB64: peerPub,
        from: widget.me,
        to: peer,
      );
    } catch (e) {
      _showError('Ошибка шифрования медиа: $e');
      return;
    }

    final now = DateTime.now();
    final id = '${now.microsecondsSinceEpoch}';
    final ts = now.millisecondsSinceEpoch;

    setState(() {
      _conversations.putIfAbsent(peer, () => []).add(
            ChatMessage(
              id: id,
              from: widget.me,
              to: peer,
              ts: ts,
              payload: '',
              kind: kind,
              mediaBytes: bytes,
              mediaName: mediaName,
              durationMs: durationMs,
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

    final t = widget.settings.theme;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: t.surface,
        title: Text('E2EE • ${peer.user}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'X448 (224-bit) • HKDF-SHA512 • AES-256-CTR • HMAC-SHA512',
              style: TextStyle(color: t.textMuted, fontSize: 11.5),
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
            Text(
              'SHA-512 от обоих ключей (256 бит). Сверь у собеседника — защита от MITM.',
              style: TextStyle(color: t.textMuted, fontSize: 12),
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

  Future<void> _applyMyProfile(UserProfile updated) async {
    setState(() {
      _myProfile = updated;
      _setCachedProfile(widget.me, updated);
    });
    widget.ws.updateProfile(updated);
    await ProfileStorage.saveProfile(widget.me, updated);
  }

  Future<void> _openEditProfileDialog() async {
    final updated = await showDialog<UserProfile>(
      context: context,
      builder: (_) => ProfileDialog(
        username: widget.me,
        initial: _myProfile,
      ),
    );
    if (updated != null && mounted) {
      await _applyMyProfile(updated);
    }
  }

  Future<void> _pickQuickAvatarPhoto() async {
    try {
      final files = await FilePicker.pickFiles(type: FileType.image);
      if (files.isEmpty || files.first.path == null) return;
      final raw = await File(files.first.path!).readAsBytes();
      final b64 = await ProfileStorage.compressImageToBase64(
        raw,
        maxSide: 180,
        maxB64Chars: 110000,
      );
      if (!mounted) return;
      await _applyMyProfile(_myProfile.copyWith(avatarB64: b64));
    } catch (e) {
      _showError('Ошибка фото: $e');
    }
  }

  void _openSettingsRoute() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          settings: widget.settings,
          onChanged: () => ProfileStorage.saveSettings(widget.settings),
        ),
      ),
    );
  }

  void _openPeerProfile(String peer) {
    final info = _peerInfo(peer);
    final fp = _hasValidX448Key(info.pubkey)
        ? widget.crypto.fingerprint(info.pubkey)
        : null;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => ProfileViewScreen(
          username: peer,
          profile: _profileFor(peer),
          profileListenable: _profileNotifierFor(peer),
          settings: widget.settings,
          isMe: false,
          isOnline: _isOnline(peer),
          fingerprint: fp,
          mediaMessages: _conversations[peer] ?? const [],
          onMessage: () {
            Navigator.of(ctx).pop();
            _openChat(peer);
          },
          onShowFingerprint:
              fp != null ? () => _showFingerprint(info) : null,
        ),
      ),
    );
  }

  void _openMyProfileRoute() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProfileViewScreen(
          username: widget.me,
          profile: _myProfile,
          profileListenable: _profileNotifierFor(widget.me),
          settings: widget.settings,
          isMe: true,
          isOnline: _connected,
          onPickPhoto: _pickQuickAvatarPhoto,
          onEdit: _openEditProfileDialog,
          onOpenSettings: _openSettingsRoute,
        ),
      ),
    );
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

  String get _myDisplayName => _myProfile.displayName.trim().isNotEmpty
      ? _myProfile.displayName.trim()
      : widget.me;

  String get _myStatusLabel => _myProfile.statusText.trim().isNotEmpty
      ? _myProfile.statusText.trim()
      : (_connected ? _myProfile.presenceLabel : 'нет связи');

  Widget _buildFolderRail() {
    final t = widget.settings.theme;
    final folders = _allFolders;
    return Container(
      width: 64,
      decoration: BoxDecoration(
        color: t.bg,
        border: Border(right: BorderSide(color: t.border)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Tooltip(
            message: 'Профиль ($_myDisplayName)',
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _openMyProfileRoute,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: ProfileAvatar(
                  name: widget.me,
                  profile: _myProfile,
                  radius: 17,
                  showPresenceDot: true,
                  dotColor:
                      _connected ? _myProfile.presenceColor : MuxColors.error,
                  ringColor: t.bg,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Divider(height: 1, indent: 12, endIndent: 12, color: t.border),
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
                    icon:
                        const Icon(Icons.create_new_folder_outlined, size: 20),
                    color: t.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Tooltip(
            message: 'Оформление',
            child: IconButton(
              onPressed: _openSettingsRoute,
              icon: const Icon(Icons.palette_outlined, size: 20),
              color: t.textMuted,
            ),
          ),
          Tooltip(
            message: 'Выйти',
            child: IconButton(
              onPressed: widget.onLogout,
              icon: const Icon(Icons.logout_rounded, size: 20),
              color: t.textMuted,
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildRailItem(ChatFolder folder) {
    final t = widget.settings.theme;
    final accent = widget.settings.accent;
    final active = folder.id == _activeFolderId;
    final unread = _unreadForFolder(folder);

    return Tooltip(
      message: folder.isSystem
          ? folder.name
          : '${folder.name} (ПКМ — удалить)',
      child: GestureDetector(
        onSecondaryTap:
            folder.isSystem ? null : () => _removeCustomFolder(folder),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _activeFolderId = folder.id),
          onLongPress:
              folder.isSystem ? null : () => _removeCustomFolder(folder),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
            decoration: BoxDecoration(
              color: active
                  ? accent.withValues(alpha: 0.16)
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
                      color: active ? accent : t.textMuted,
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
                            color: accent,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '$unread',
                            style: TextStyle(
                              color: t.bg,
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
                    color: active ? accent : t.textMuted,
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

  Widget _buildFolderBar() {
    final t = widget.settings.theme;
    final accent = widget.settings.accent;
    final folders = _allFolders;
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: t.surface,
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        children: [
          for (final folder in folders)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: GestureDetector(
                onLongPress:
                    folder.isSystem ? null : () => _removeCustomFolder(folder),
                child: ChoiceChip(
                  label: Text(folder.name),
                  selected: folder.id == _activeFolderId,
                  onSelected: (_) =>
                      setState(() => _activeFolderId = folder.id),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: t.surfaceElevated,
                  selectedColor: accent.withValues(alpha: 0.2),
                  side: BorderSide(
                    color: folder.id == _activeFolderId
                        ? accent.withValues(alpha: 0.5)
                        : t.border,
                  ),
                  labelStyle: TextStyle(
                    color: folder.id == _activeFolderId ? accent : t.textMuted,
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
            color: t.textMuted,
          ),
        ],
      ),
    );
  }

  Widget _buildSplitter() {
    final t = widget.settings.theme;
    final accent = widget.settings.accent;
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
                  ? accent.withValues(alpha: 0.7)
                  : t.border,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSidebar({required bool collapsed, required bool isDesktop}) {
    final t = widget.settings.theme;
    final accent = widget.settings.accent;
    final contacts = _filteredContacts();

    return Container(
      color: t.surface,
      child: Column(
        children: [
          Container(
            height: 58,
            padding: EdgeInsets.symmetric(horizontal: collapsed ? 8 : 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: t.border)),
            ),
            child: collapsed
                ? Center(
                    child: Tooltip(
                      message: 'Развернуть панель',
                      child: IconButton(
                        onPressed: () =>
                            setState(() => _sidebarCollapsed = false),
                        icon: const Icon(Icons.menu_rounded),
                        color: t.textMuted,
                      ),
                    ),
                  )
                : Row(
                    children: [
                      if (!isDesktop) ...[
                        InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => setState(() => _mobileTab = 3),
                          child: ProfileAvatar(
                            name: widget.me,
                            profile: _myProfile,
                            radius: 17,
                            showPresenceDot: true,
                            dotColor: _connected
                                ? _myProfile.presenceColor
                                : MuxColors.error,
                            ringColor: t.surface,
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: isDesktop
                              ? _openMyProfileRoute
                              : () => setState(() => _mobileTab = 3),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      _myDisplayName,
                                      overflow: TextOverflow.ellipsis,
                                      style: _myProfile.fontPreset.apply(
                                        TextStyle(
                                          color: t.textPrimary,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                        ),
                                        preserveWeight: true,
                                      ),
                                    ),
                                  ),
                                  if (_myProfile.badge != ProfileBadge.none) ...[
                                    const SizedBox(width: 5),
                                    ProfileBadgeIcon(
                                      badge: _myProfile.badge,
                                      color: _myProfile.accentColor,
                                      size: 15,
                                    ),
                                  ],
                                ],
                              ),
                              Text(
                                _myStatusLabel,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: t.textMuted,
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
                          color: t.textMuted,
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
                          color: t.textMuted,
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
                            style: TextStyle(color: t.textMuted, fontSize: 13),
                          ),
                        ),
                      ))
                : ListView.builder(
                    padding: EdgeInsets.fromLTRB(
                      8,
                      8,
                      8,
                      isDesktop ? 12 : 96,
                    ),
                    itemCount: contacts.length,
                    itemBuilder: (context, i) {
                      final contact = contacts[i];
                      final online = _isOnline(contact.user);
                      final selected = _selectedPeer == contact.user;
                      final profile = _profileFor(contact.user);
                      final name = profile.displayName.trim().isNotEmpty
                          ? profile.displayName.trim()
                          : contact.user;
                      final history = _conversations[contact.user];
                      final lastMsg = (history != null && history.isNotEmpty)
                          ? history.last
                          : null;
                      final unread = _unread[contact.user] ?? 0;

                      if (collapsed) {
                        return Tooltip(
                          message: '$name (${online ? 'онлайн' : 'оффлайн'})',
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            decoration: BoxDecoration(
                              color: selected
                                  ? accent.withValues(alpha: 0.16)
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
                                      ProfileAvatar(
                                        name: contact.user,
                                        profile: profile,
                                        radius: 20,
                                        showPresenceDot: true,
                                        dotColor: online
                                            ? profile.presenceColor
                                            : t.textMuted,
                                        ringColor: t.surface,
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
                                              color: accent,
                                              borderRadius:
                                                  BorderRadius.circular(9),
                                            ),
                                            child: Text(
                                              '$unread',
                                              style: TextStyle(
                                                color: t.bg,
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
                              ? accent.withValues(alpha: 0.14)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _openChat(contact.user),
                            onLongPress: () => _openPeerProfile(contact.user),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  GestureDetector(
                                    onTap: () =>
                                        _openPeerProfile(contact.user),
                                    child: ProfileAvatar(
                                      name: contact.user,
                                      profile: profile,
                                      radius: 21,
                                      showPresenceDot: true,
                                      dotColor: online
                                          ? profile.presenceColor
                                          : t.textMuted,
                                      ringColor: t.surface,
                                    ),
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
                                              child: Row(
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      name,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: profile.fontPreset
                                                          .apply(
                                                        TextStyle(
                                                          color: t.textPrimary,
                                                          fontSize: 14.5,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                        preserveWeight: true,
                                                      ),
                                                    ),
                                                  ),
                                                  if (profile.badge !=
                                                      ProfileBadge.none) ...[
                                                    const SizedBox(width: 4),
                                                    ProfileBadgeIcon(
                                                      badge: profile.badge,
                                                      color:
                                                          profile.accentColor,
                                                      size: 14,
                                                    ),
                                                  ],
                                                  if (profile
                                                      .statusEmoji.isNotEmpty)
                                                    Text(
                                                      ' ${profile.statusEmoji}',
                                                      style: const TextStyle(
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                            if (lastMsg != null)
                                              Text(
                                                _formatShortTime(
                                                  lastMsg.dateTime,
                                                ),
                                                style: TextStyle(
                                                  color: t.textMuted,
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
                                                lastMsg?.previewText ??
                                                    (profile.statusText
                                                            .trim()
                                                            .isNotEmpty
                                                        ? profile.statusText
                                                            .trim()
                                                        : (online
                                                            ? profile
                                                                .presenceLabel
                                                            : 'оффлайн')),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: t.textMuted,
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
                                                  color: accent,
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: Text(
                                                  '$unread',
                                                  style: TextStyle(
                                                    color: t.bg,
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

  Widget _buildContactsTab() {
    final t = widget.settings.theme;
    final contacts = _allContacts();
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: t.surface,
        foregroundColor: t.textPrimary,
        elevation: 0,
        title: Text('Контакты (${contacts.length})'),
      ),
      body: contacts.isEmpty
          ? Center(
              child: Text(
                'Пока никого в сети',
                style: TextStyle(color: t.textMuted),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 104),
              itemCount: contacts.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, i) {
                final c = contacts[i];
                final profile = _profileFor(c.user);
                final online = _isOnline(c.user);
                final displayName = profile.displayName.trim().isNotEmpty
                    ? profile.displayName.trim()
                    : c.user;
                return Container(
                  decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: t.border),
                  ),
                  child: ListTile(
                    onTap: () => _openPeerProfile(c.user),
                    leading: ProfileAvatar(
                      name: c.user,
                      profile: profile,
                      radius: 22,
                      showPresenceDot: true,
                      dotColor: online ? profile.presenceColor : t.textMuted,
                      ringColor: t.surface,
                    ),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            displayName,
                            overflow: TextOverflow.ellipsis,
                            style: profile.fontPreset.apply(
                              TextStyle(
                                color: t.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                              preserveWeight: true,
                            ),
                          ),
                        ),
                        if (profile.badge != ProfileBadge.none) ...[
                          const SizedBox(width: 6),
                          ProfileBadgeIcon(
                            badge: profile.badge,
                            color: profile.accentColor,
                            size: 16,
                          ),
                        ],
                      ],
                    ),
                    subtitle: Text(
                      profile.statusText.trim().isNotEmpty
                          ? '@${c.user} • ${profile.statusText}'
                          : '@${c.user} • ${online ? profile.presenceLabel : 'оффлайн'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: t.textMuted, fontSize: 12.5),
                    ),
                    trailing: IconButton(
                      tooltip: 'Написать',
                      onPressed: () => _openChat(c.user),
                      icon: Icon(
                        Icons.chat_bubble_outline_rounded,
                        color: widget.settings.accent,
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildFloatingPillNav() {
    final t = widget.settings.theme;
    final accent = widget.settings.accent;
    final compact = widget.settings.navStyle == MuxNavStyle.pillCompact;
    final unread = _totalUnread;

    Widget navItem({
      required int idx,
      required String label,
      Widget? customIcon,
      IconData? icon,
      int badgeCount = 0,
    }) {
      final active = _mobileTab == idx;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: () => setState(() => _mobileTab = idx),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: EdgeInsets.symmetric(vertical: compact ? 8 : 6),
            decoration: BoxDecoration(
              color: active
                  ? accent.withValues(alpha: 0.16)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(26),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    customIcon ??
                        Icon(
                          icon,
                          size: 22,
                          color: active ? accent : t.textPrimary,
                        ),
                    if (badgeCount > 0)
                      Positioned(
                        right: -10,
                        top: -5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: accent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$badgeCount',
                            style: TextStyle(
                              color: t.bg,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (!compact) ...[
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: active ? accent : t.textPrimary,
                      fontSize: 10.5,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Positioned(
      left: 16,
      right: 16,
      bottom: 12,
      child: SafeArea(
        top: false,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              decoration: BoxDecoration(
                color: t.surface.withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(32),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.12),
                ),
              ),
              child: Row(
                children: [
                  navItem(
                    idx: 0,
                    label: 'Чаты',
                    icon: Icons.chat_bubble_outline_rounded,
                    badgeCount: unread,
                  ),
                  navItem(
                    idx: 1,
                    label: 'Контакты',
                    icon: Icons.person_outline_rounded,
                  ),
                  navItem(
                    idx: 2,
                    label: 'Настройки',
                    icon: Icons.settings_outlined,
                  ),
                  navItem(
                    idx: 3,
                    label: 'Профиль',
                    customIcon: ProfileAvatar(
                      name: widget.me,
                      profile: _myProfile,
                      radius: 12,
                      ringColor: t.surface,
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

  Widget _buildChatArea({required bool showBackButton}) {
    final t = widget.settings.theme;
    final peer = _selectedPeer;
    if (peer == null) {
      return Center(
        child: Text(
          'Выбери чат слева',
          style: TextStyle(color: t.textMuted, fontSize: 14),
        ),
      );
    }

    final info = _peerInfo(peer);
    final validKey = _hasValidX448Key(info.pubkey);

    return ChatScreen(
      key: ValueKey(peer),
      peer: info,
      peerProfile: _profileFor(peer),
      me: widget.me,
      messages: _conversations[peer] ?? const [],
      isPeerOnline: _isOnline(peer),
      settings: widget.settings,
      isEncrypted: validKey,
      badgeLabel: validKey ? 'E2EE • X448' : 'PLAINTEXT',
      onBadgeTap: validKey ? () => _showFingerprint(info) : null,
      onPeerTap: () => _openPeerProfile(peer),
      showBackButton: showBackButton,
      onBack: () => setState(() => _selectedPeer = null),
      onSend: (text) => _sendMessage(peer, text),
      onSendImage: (bytes, name) => _sendMedia(
        peer: peer,
        kind: MuxContentKind.image,
        meta: {'name': name},
        bytes: bytes,
        mediaName: name,
      ),
      onSendVoice: (bytes, durationMs, ext) => _sendMedia(
        peer: peer,
        kind: MuxContentKind.voice,
        meta: {'ext': ext, 'durationMs': durationMs},
        bytes: bytes,
        durationMs: durationMs,
      ),
      onSendVideoNote: (bytes, durationMs, ext) => _sendMedia(
        peer: peer,
        kind: MuxContentKind.videoNote,
        meta: {'ext': ext, 'durationMs': durationMs},
        bytes: bytes,
        durationMs: durationMs,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.settings,
      builder: (context, _) {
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

              if (_selectedPeer != null) {
                return _buildChatArea(showBackButton: true);
              }

              final body = switch (_mobileTab) {
                1 => _buildContactsTab(),
                2 => SettingsScreen(
                    settings: widget.settings,
                    showBackButton: false,
                    onChanged: () =>
                        ProfileStorage.saveSettings(widget.settings),
                  ),
                3 => ProfileViewScreen(
                    username: widget.me,
                    profile: _myProfile,
                    profileListenable: _profileNotifierFor(widget.me),
                    settings: widget.settings,
                    isMe: true,
                    isOnline: _connected,
                    showBackButton: false,
                    onPickPhoto: _pickQuickAvatarPhoto,
                    onEdit: _openEditProfileDialog,
                    onOpenSettings: () => setState(() => _mobileTab = 2),
                  ),
                _ => _buildSidebar(collapsed: false, isDesktop: false),
              };

              return Stack(
                children: [
                  Positioned.fill(child: body),
                  _buildFloatingPillNav(),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
