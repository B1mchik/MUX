import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path_provider/path_provider.dart';

import '../models/mux_settings.dart';
import '../models/user_profile.dart';

class ProfileStorage {
  static Future<File> _settingsFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/mux_settings.json');
  }

  static Future<File> _profileFile(String username) async {
    final dir = await getApplicationSupportDirectory();
    final safe = username.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return File('${dir.path}/mux_profile_$safe.json');
  }

  static Future<void> loadSettings(MuxSettings settings) async {
    try {
      final f = await _settingsFile();
      if (!f.existsSync()) return;
      final decoded = jsonDecode(await f.readAsString());
      if (decoded is Map<String, dynamic>) {
        settings.loadFromJson(decoded);
      }
    } catch (_) {}
  }

  static Future<void> saveSettings(MuxSettings settings) async {
    try {
      final f = await _settingsFile();
      await f.writeAsString(jsonEncode(settings.toJson()), flush: true);
    } catch (_) {}
  }

  static Future<UserProfile?> loadProfile(String username) async {
    try {
      final f = await _profileFile(username);
      if (!f.existsSync()) return null;
      final decoded = jsonDecode(await f.readAsString());
      if (decoded is Map<String, dynamic>) {
        return UserProfile.fromJson(decoded);
      }
    } catch (_) {}
    return null;
  }

  static Future<void> saveProfile(String username, UserProfile profile) async {
    try {
      final f = await _profileFile(username);
      await f.writeAsString(jsonEncode(profile.toJson()), flush: true);
    } catch (_) {}
  }

  static Future<String> compressImageToBase64(
    Uint8List rawBytes, {
    int maxSide = 192,
    int maxB64Chars = 180000,
  }) async {
    var side = maxSide;
    for (var attempt = 0; attempt < 3; attempt++) {
      final probe = await ui.instantiateImageCodec(rawBytes);
      final probeFrame = await probe.getNextFrame();
      final w = probeFrame.image.width;
      final h = probeFrame.image.height;
      probeFrame.image.dispose();
      probe.dispose();

      final largest = math.max(w, h);
      final codec = largest > side
          ? await ui.instantiateImageCodec(
              rawBytes,
              targetWidth: w >= h ? side : null,
              targetHeight: h > w ? side : null,
            )
          : await ui.instantiateImageCodec(rawBytes);

      final frame = await codec.getNextFrame();
      final bd = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();

      if (bd == null) break;
      final b64 = base64Encode(bd.buffer.asUint8List());
      if (b64.length <= maxB64Chars) return b64;
      side = (side * 0.65).round();
    }
    throw StateError('Картинка слишком тяжёлая даже после сжатия');
  }
}
