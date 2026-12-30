
class ChatMessage
{
  final String id;
  final String from; 
  final String to;
  final int ts; 
  final String payload; 

  const ChatMessage
  ({
    required this.id, 
    required this.from,
    required this.to, 
    required this.ts,
    required this.payload
  });

  DateTime get dateTime => DateTime.fromMillisecondsSinceEpoch(ts);

  factory ChatMessage.fromJson(Map<String, dynamic> json)
  {
    return ChatMessage
    (
    id: json['id'] as String? ?? '',
    from: json['from'] as String? ?? '',
    to: json['to'] as String? ?? '',
    ts: json['ts'] as int? ?? 0,
    payload: json['payload'] as String? ?? ''
    );
  }
  Map<String, dynamic> toSendJson()
  {
    return 
    {
      'type': 'message',
      'id': id,
      'to': to,
      'payload': payload,
    };
  }
}
