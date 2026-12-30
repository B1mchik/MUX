import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// Inner payload type byte (encrypted inside ciphertext — hidden even from server!).
enum MuxContentKind {
  text(0x01),
  image(0x02),
  voice(0x03);

  final int byte;
  const MuxContentKind(this.byte);

  static MuxContentKind fromByte(int b) {
    return switch (b) {
      0x01 => MuxContentKind.text,
      0x02 => MuxContentKind.image,
      0x03 => MuxContentKind.voice,
      _ => throw FormatException('Unknown content kind: $b'),
    };
  }
}

class MuxDecryptedPayload {
  final MuxContentKind kind;
  final Uint8List data;

  const MuxDecryptedPayload({required this.kind, required this.data});
}

// Native C signatures matching mux_crypto.h
typedef _KeygenNative = Int32 Function(Pointer<Uint8>, Pointer<Uint8>);
typedef _KeygenDart = int Function(Pointer<Uint8>, Pointer<Uint8>);

typedef _CryptNative = Int32 Function(
  Pointer<Uint8>, // my_priv
  Pointer<Uint8>, // peer_pub
  Pointer<Uint8>, // aad
  Size,           // aad_len
  Pointer<Uint8>, // in (plaintext or envelope)
  Size,           // in_len
  Pointer<Uint8>, // out
  Size,           // out_cap
  Pointer<Size>,  // out_len
);
typedef _CryptDart = int Function(
  Pointer<Uint8>,
  Pointer<Uint8>,
  Pointer<Uint8>,
  int,
  Pointer<Uint8>,
  int,
  Pointer<Uint8>,
  int,
  Pointer<Size>,
);

typedef _FingerprintNative = Int32 Function(
  Pointer<Uint8>,
  Pointer<Uint8>,
  Pointer<Uint8>,
);
typedef _FingerprintDart = int Function(
  Pointer<Uint8>,
  Pointer<Uint8>,
  Pointer<Uint8>,
);

typedef _SecureZeroNative = Void Function(Pointer<Void>, Size);
typedef _SecureZeroDart = void Function(Pointer<Void>, int);

/// Dart FFI bridge to our OpenSSL-backed libmux_crypto (X448-224 + HKDF-SHA512
/// + AES-256-CTR + Encrypt-then-MAC HMAC-SHA512).
class CryptoService {
  static const int x448KeyLen = 56;
  static const int envelopeOverhead = 113; // 1B ver + 32B salt + 16B iv + 64B mac
  static const int fingerprintLen = 64;
  static const int errOk = 0;

  bool _loaded = false;
  late final _KeygenDart _keygen;
  late final _CryptDart _encrypt;
  late final _CryptDart _decrypt;
  late final _FingerprintDart _fingerprint;
  late final _SecureZeroDart _secureZero;

  // Keep private key strictly in native heap (outside Dart GC relocation)
  Pointer<Uint8>? _privPtr;
  Uint8List? _pubBytes;
  String? _pubB64;

  String? get publicKeyBase64 => _pubB64;

  DynamicLibrary _openLibrary() {
    if (Platform.isLinux) {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      final bundled = '$exeDir/lib/libmux_crypto.so';
      if (File(bundled).existsSync()) return DynamicLibrary.open(bundled);

      final nextToExe = '$exeDir/libmux_crypto.so';
      if (File(nextToExe).existsSync()) return DynamicLibrary.open(nextToExe);

      final home = Platform.environment['HOME'] ?? '';
      return DynamicLibrary.open('$home/mux/crypto/build/libmux_crypto.so');
    }
    if (Platform.isAndroid) return DynamicLibrary.open('libmux_crypto.so');
    if (Platform.isWindows) return DynamicLibrary.open('mux_crypto.dll');
    throw UnsupportedError('Unsupported platform for libmux_crypto');
  }

  void _ensureLoaded() {
    if (_loaded) return;
    final lib = _openLibrary();
    _keygen = lib.lookupFunction<_KeygenNative, _KeygenDart>('mux_x448_keygen');
    _encrypt = lib.lookupFunction<_CryptNative, _CryptDart>('mux_encrypt');
    _decrypt = lib.lookupFunction<_CryptNative, _CryptDart>('mux_decrypt');
    _fingerprint = lib.lookupFunction<_FingerprintNative, _FingerprintDart>(
      'mux_fingerprint_sha512',
    );
    _secureZero = lib.lookupFunction<_SecureZeroNative, _SecureZeroDart>(
      'mux_secure_zero',
    );
    _loaded = true;
  }

  String generateKeyPair() {
    _ensureLoaded();
    clear();

    final privPtr = calloc<Uint8>(x448KeyLen);
    final pubPtr = calloc<Uint8>(x448KeyLen);
    try {
      final rc = _keygen(privPtr, pubPtr);
      if (rc != errOk) {
        _secureZero(privPtr.cast<Void>(), x448KeyLen);
        calloc.free(privPtr);
        throw StateError('mux_x448_keygen failed: $rc');
      }
      // Copy public key into Dart heap; keep private key in native heap
      final pubCopy = Uint8List.fromList(pubPtr.asTypedList(x448KeyLen));
      _privPtr = privPtr;
      _pubBytes = pubCopy;
      _pubB64 = base64Encode(pubCopy);
      return _pubB64!;
    } catch (_) {
      if (_privPtr == null) {
        _secureZero(privPtr.cast<Void>(), x448KeyLen);
        calloc.free(privPtr);
      }
      rethrow;
    } finally {
      calloc.free(pubPtr);
    }
  }

  Uint8List _decodePeerPub(String peerPubB64) {
    final bytes = base64Decode(peerPubB64);
    if (bytes.length != x448KeyLen) {
      throw FormatException('Invalid X448 public key length: ${bytes.length}');
    }
    return bytes;
  }

  Uint8List _buildAad(String from, String to) =>
      Uint8List.fromList(utf8.encode('v1|$from|$to'));

  /// Encrypt arbitrary binary payload + hidden 1-byte content kind.
  String encryptBytes({
    required MuxContentKind kind,
    required Uint8List data,
    required String peerPubB64,
    required String from,
    required String to,
  }) {
    _ensureLoaded();
    final privPtr = _privPtr;
    if (privPtr == null) {
      throw StateError('Local X448 keypair not initialized');
    }

    final peerPub = _decodePeerPub(peerPubB64);
    final aad = _buildAad(from, to);

    // Prepend 1-byte kind inside plaintext so server can't distinguish text/image/voice
    final innerLen = 1 + data.length;
    final outCap = envelopeOverhead + innerLen;

    final peerPtr = calloc<Uint8>(x448KeyLen);
    final aadPtr = aad.isEmpty ? nullptr.cast<Uint8>() : calloc<Uint8>(aad.length);
    final ptPtr = calloc<Uint8>(innerLen);
    final outPtr = calloc<Uint8>(outCap);
    final outLenPtr = calloc<Size>();

    try {
      peerPtr.asTypedList(x448KeyLen).setAll(0, peerPub);
      if (aad.isNotEmpty) {
        aadPtr.asTypedList(aad.length).setAll(0, aad);
      }

      final ptView = ptPtr.asTypedList(innerLen);
      ptView[0] = kind.byte;
      ptView.setAll(1, data);

      final rc = _encrypt(
        privPtr,
        peerPtr,
        aadPtr,
        aad.length,
        ptPtr,
        innerLen,
        outPtr,
        outCap,
        outLenPtr,
      );
      if (rc != errOk) {
        throw StateError('mux_encrypt failed: $rc');
      }

      // Copy out of native memory BEFORE finally frees outPtr!
      final envBytes = Uint8List.fromList(outPtr.asTypedList(outLenPtr.value));
      return base64Encode(envBytes);
    } finally {
      _secureZero(ptPtr.cast<Void>(), innerLen);
      calloc.free(ptPtr);
      if (aad.isNotEmpty) calloc.free(aadPtr);
      calloc.free(peerPtr);
      calloc.free(outPtr);
      calloc.free(outLenPtr);
    }
  }

  /// Verify HMAC-SHA512 + AAD (inside C/OpenSSL) and decrypt binary payload.
  MuxDecryptedPayload decryptBytes({
    required String envelopeB64,
    required String peerPubB64,
    required String from,
    required String to,
  }) {
    _ensureLoaded();
    final privPtr = _privPtr;
    if (privPtr == null) {
      throw StateError('Local X448 keypair not initialized');
    }

    final peerPub = _decodePeerPub(peerPubB64);
    final aad = _buildAad(from, to);
    final envBytes = base64Decode(envelopeB64);
    if (envBytes.length < envelopeOverhead + 1) {
      throw const FormatException('Envelope too short');
    }

    final outCap = envBytes.length - envelopeOverhead;
    final peerPtr = calloc<Uint8>(x448KeyLen);
    final aadPtr = aad.isEmpty ? nullptr.cast<Uint8>() : calloc<Uint8>(aad.length);
    final envPtr = calloc<Uint8>(envBytes.length);
    final outPtr = calloc<Uint8>(outCap);
    final outLenPtr = calloc<Size>();

    try {
      peerPtr.asTypedList(x448KeyLen).setAll(0, peerPub);
      if (aad.isNotEmpty) {
        aadPtr.asTypedList(aad.length).setAll(0, aad);
      }
      envPtr.asTypedList(envBytes.length).setAll(0, envBytes);

      final rc = _decrypt(
        privPtr,
        peerPtr,
        aadPtr,
        aad.length,
        envPtr,
        envBytes.length,
        outPtr,
        outCap,
        outLenPtr,
      );
      if (rc != errOk) {
        throw StateError('Authentication/decryption failed (rc=$rc)');
      }

      final clearLen = outLenPtr.value;
      if (clearLen < 1) {
        throw const FormatException('Missing inner kind byte');
      }

      final clearCopy = Uint8List.fromList(outPtr.asTypedList(clearLen));
      final kind = MuxContentKind.fromByte(clearCopy[0]);
      final body = Uint8List.sublistView(clearCopy, 1);
      return MuxDecryptedPayload(kind: kind, data: body);
    } finally {
      _secureZero(outPtr.cast<Void>(), outCap);
      calloc.free(outPtr);
      if (aad.isNotEmpty) calloc.free(aadPtr);
      calloc.free(peerPtr);
      calloc.free(envPtr);
      calloc.free(outLenPtr);
    }
  }

  String encryptText({
    required String text,
    required String peerPubB64,
    required String from,
    required String to,
  }) {
    return encryptBytes(
      kind: MuxContentKind.text,
      data: Uint8List.fromList(utf8.encode(text)),
      peerPubB64: peerPubB64,
      from: from,
      to: to,
    );
  }

  /// Symmetric 256-bit visual fingerprint from SHA-512 over sorted X448 keys.
  String fingerprint(String peerPubB64) {
    _ensureLoaded();
    final myPub = _pubBytes;
    if (myPub == null) return '';

    final peerPub = _decodePeerPub(peerPubB64);
    final aPtr = calloc<Uint8>(x448KeyLen);
    final bPtr = calloc<Uint8>(x448KeyLen);
    final fpPtr = calloc<Uint8>(fingerprintLen);

    try {
      aPtr.asTypedList(x448KeyLen).setAll(0, myPub);
      bPtr.asTypedList(x448KeyLen).setAll(0, peerPub);

      final rc = _fingerprint(aPtr, bPtr, fpPtr);
      if (rc != errOk) {
        throw StateError('mux_fingerprint_sha512 failed: $rc');
      }

      // First 32 bytes (256 bits) formatted as 4 lines of 4 hex groups
      final hex = fpPtr
          .asTypedList(32)
          .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
          .join();
      final groups = <String>[];
      for (var i = 0; i < hex.length; i += 4) {
        groups.add(hex.substring(i, i + 4));
      }
      final lines = <String>[];
      for (var i = 0; i < groups.length; i += 4) {
        lines.add(groups.sublist(i, i + 4).join(' '));
      }
      return lines.join('\n');
    } finally {
      calloc.free(aPtr);
      calloc.free(bPtr);
      calloc.free(fpPtr);
    }
  }

  void clear() {
    final privPtr = _privPtr;
    if (privPtr != null) {
      if (_loaded) _secureZero(privPtr.cast<Void>(), x448KeyLen);
      calloc.free(privPtr);
      _privPtr = null;
    }
    _pubBytes = null;
    _pubB64 = null;
  }
}
