import 'dart:typed_data';

import '../services/crypto_service.dart';
import '../services/media_codec.dart';

class ChatMessage {
  final String id;
  final String from;
  final String to;
  final int ts;
  final String payload;
  final MuxContentKind kind;
  final Uint8List? mediaBytes;
  final String? mediaName;
  final int? durationMs;

  const ChatMessage({
    required this.id,
    required this.from,
    required this.to,
    required this.ts,
    required this.payload,
    this.kind = MuxContentKind.text,
    this.mediaBytes,
    this.mediaName,
    this.durationMs,
  });

  DateTime get dateTime => DateTime.fromMillisecondsSinceEpoch(ts);

  String get previewText => switch (kind) {
        MuxContentKind.text => payload,
        MuxContentKind.image => '📷 Фото',
        MuxContentKind.voice =>
          '🎤 Голосовое (${formatDurationMs(durationMs ?? 0)})',
        MuxContentKind.videoNote => (durationMs != null && durationMs! > 0)
            ? '🎥 Кружочек (${formatDurationMs(durationMs!)})'
            : '🎥 Кружочек',
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] as String? ?? '',
      from: json['from'] as String? ?? '',
      to: json['to'] as String? ?? '',
      ts: json['ts'] as int? ?? 0,
      payload: json['payload'] as String? ?? '',
    );
  }

  Map<String, dynamic> toSendJson() {
    return {
      'type': 'message',
      'id': id,
      'to': to,
      'payload': payload,
    };
  }
}
