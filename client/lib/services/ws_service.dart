import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/chat_message.dart';
import '../models/user_info.dart';
import '../models/user_profile.dart';

class ProfileUpdateEvent {
  final String user;
  final UserProfile profile;

  const ProfileUpdateEvent({
    required this.user,
    required this.profile,
  });
}

class WsService {
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  String? currentUser;

  final _usersCtrl = StreamController<List<UserInfo>>.broadcast();
  final _messagesCtrl = StreamController<ChatMessage>.broadcast();
  final _profilesCtrl = StreamController<ProfileUpdateEvent>.broadcast();
  final _errorsCtrl = StreamController<String>.broadcast();
  final _connectedCtrl = StreamController<bool>.broadcast();

  Stream<List<UserInfo>> get users => _usersCtrl.stream;
  Stream<ChatMessage> get messages => _messagesCtrl.stream;
  Stream<ProfileUpdateEvent> get profiles => _profilesCtrl.stream;
  Stream<String> get errors => _errorsCtrl.stream;
  Stream<bool> get connected => _connectedCtrl.stream;

  bool get isConnected => _channel != null;

  Future<void> connect(
    String url,
    String username, {
    String pubkey = '',
  }) async {
    await disconnect();

    final channel = WebSocketChannel.connect(Uri.parse(url));
    try {
      await channel.ready;
    } catch (e) {
      _emit(_connectedCtrl, false);
      rethrow;
    }

    _channel = channel;
    currentUser = username;

    _sub = channel.stream.listen(
      _handleIncoming,
      onError: (Object error) {
        if (_channel != channel) return;
        _emit(_errorsCtrl, error.toString());
        _emit(_connectedCtrl, false);
      },
      onDone: () {
        if (_channel != channel) return;
        _channel = null;
        currentUser = null;
        _emit(_connectedCtrl, false);
      },
    );

    _emit(_connectedCtrl, true);
    _send({
      'type': 'register',
      'user': username,
      'pubkey': pubkey,
    });
  }

  void sendMessage(ChatMessage msg) {
    _send(msg.toSendJson());
  }

  void updateProfile(UserProfile profile) {
    _send({
      'type': 'update_profile',
      'profile': profile.toJson(),
    });
  }

  void _send(Map<String, dynamic> data) {
    final channel = _channel;
    if (channel == null) {
      _emit(_errorsCtrl, 'not connected');
      return;
    }
    channel.sink.add(jsonEncode(data));
  }

  void _handleIncoming(dynamic raw) {
    if (raw is! String) return;

    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      _emit(_errorsCtrl, 'invalid json from server');
      return;
    }

    if (decoded is! Map<String, dynamic>) return;

    switch (decoded['type']) {
      case 'users':
        final rawList = decoded['list'];
        if (rawList is List) {
          final list = rawList
              .whereType<Map<String, dynamic>>()
              .map(UserInfo.fromJson)
              .toList();
          _emit(_usersCtrl, list);
        }

      case 'message':
        _emit(_messagesCtrl, ChatMessage.fromJson(decoded));

      case 'profile':
        final user = decoded['user'] as String?;
        final rawProf = decoded['profile'];
        if (user != null && rawProf is Map<String, dynamic>) {
          _emit(
            _profilesCtrl,
            ProfileUpdateEvent(
              user: user,
              profile: UserProfile.fromJson(rawProf),
            ),
          );
        }

      case 'error':
        final reason = decoded['reason'] as String? ?? 'unknown error';
        _emit(_errorsCtrl, reason);
    }
  }

  void _emit<T>(StreamController<T> ctrl, T value) {
    if (!ctrl.isClosed) ctrl.add(value);
  }

  Future<void> disconnect() async {
    final sub = _sub;
    final channel = _channel;
    _sub = null;
    _channel = null;
    currentUser = null;

    await sub?.cancel();
    await channel?.sink.close();
    _emit(_connectedCtrl, false);
  }

  Future<void> dispose() async {
    await disconnect();
    await _usersCtrl.close();
    await _messagesCtrl.close();
    await _profilesCtrl.close();
    await _errorsCtrl.close();
    await _connectedCtrl.close();
  }
}
