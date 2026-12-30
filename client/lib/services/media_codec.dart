import 'dart:convert';
import 'dart:typed_data';

class DecodedMedia {
  final Map<String, dynamic> meta;
  final Uint8List bytes;

  const DecodedMedia({required this.meta, required this.bytes});
}

/// Binary framing stored INSIDE our X448-224 encrypted payload:
/// [4B big-endian headerLen][UTF-8 JSON meta][raw media bytes]
class MediaCodec {
  // Raw cap 8 MiB => ~10.7 MiB Base64 (safely under Boost.Beast's 16 MiB limit)
  static const int maxMediaBytes = 8 * 1024 * 1024;

  static Uint8List encode({
    required Map<String, dynamic> meta,
    required Uint8List bytes,
  }) {
    final metaBytes = Uint8List.fromList(utf8.encode(jsonEncode(meta)));
    final out = Uint8List(4 + metaBytes.length + bytes.length);
    ByteData.sublistView(out, 0, 4)
        .setUint32(0, metaBytes.length, Endian.big);
    out.setAll(4, metaBytes);
    out.setAll(4 + metaBytes.length, bytes);
    return out;
  }

  static DecodedMedia decode(Uint8List body) {
    if (body.length < 4) {
      throw const FormatException('Media body too short');
    }
    final headerLen =
        ByteData.sublistView(body, 0, 4).getUint32(0, Endian.big);
    if (headerLen > body.length - 4) {
      throw const FormatException('Invalid media header length');
    }

    final metaJson = utf8.decode(Uint8List.sublistView(body, 4, 4 + headerLen));
    final decoded = jsonDecode(metaJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid media meta JSON');
    }

    final bytes = Uint8List.fromList(
      Uint8List.sublistView(body, 4 + headerLen),
    );
    return DecodedMedia(meta: decoded, bytes: bytes);
  }
}

String formatDurationMs(int ms) {
  final totalSec = (ms / 1000).round();
  final m = totalSec ~/ 60;
  final s = (totalSec % 60).toString().padLeft(2, '0');
  return '$m:$s';
}
