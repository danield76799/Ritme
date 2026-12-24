import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';

class SecurityHelper {
  static const String _v2Prefix = 'pbkdf2_sha256';
  static const int _defaultIterations = 10000;
  static const int _derivedKeyLength = 32;
  static const String _legacyDefaultSalt = 'ritme_default_salt_2024';

  /// True als [storedHash] het moderne PBKDF2-formaat heeft.
  static bool isModernHash(String storedHash) =>
      storedHash.startsWith('$_v2Prefix\$');

  /// Constante-tijd vergelijking tegen timing-aanvallen.
  static bool constantTimeEquals(String a, String b) {
    final bytesA = utf8.encode(a);
    final bytesB = utf8.encode(b);
    if (bytesA.length != bytesB.length) return false;
    var diff = 0;
    for (var i = 0; i < bytesA.length; i++) {
      diff |= bytesA[i] ^ bytesB[i];
    }
    return diff == 0;
  }

  /// Hash een PIN met PBKDF2-HMAC-SHA256 en een cryptografisch willekeurige salt.
  static String hashPin(String pin, {String? salt}) {
    final effectiveSalt = salt ?? generateSalt();
    final derived = _pbkdf2Sha256(
      utf8.encode(pin),
      utf8.encode(effectiveSalt),
      _defaultIterations,
      _derivedKeyLength,
    );
    return '$_v2Prefix\$$_defaultIterations\$$effectiveSalt\$${_toHex(derived)}';
  }

  /// Verifieer een PIN tegen een opgeslagen hash (modern PBKDF2 of legacy SHA-256).
  static bool verifyPin(String pin, String hashedPin, {String? salt}) {
    if (hashedPin.isEmpty) return false;
    if (isModernHash(hashedPin)) {
      final parts = hashedPin.split('\$');
      if (parts.length != 4) return false;
      final iterations = int.tryParse(parts[1]);
      if (iterations == null || iterations <= 0) return false;
      final storedSalt = parts[2];
      final storedHex = parts[3];
      final derived = _pbkdf2Sha256(
        utf8.encode(pin),
        utf8.encode(storedSalt),
        iterations,
        _derivedKeyLength,
      );
      return constantTimeEquals(_toHex(derived), storedHex);
    }

    // Backwards compatibility voor oudere SHA-256 hashes.
    final legacyHash = _legacySha256(pin, salt: salt);
    return constantTimeEquals(legacyHash, hashedPin);
  }

  /// Genereer een cryptografisch willekeurige salt (128 bit).
  static String generateSalt() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return base64Url.encode(bytes);
  }

  static String _legacySha256(String pin, {String? salt}) {
    final effectiveSalt = salt ?? _legacyDefaultSalt;
    final bytes = utf8.encode(pin + effectiveSalt);
    return sha256.convert(bytes).toString();
  }

  static Uint8List _pbkdf2Sha256(
    List<int> password,
    List<int> salt,
    int iterations,
    int keyLength,
  ) {
    final hmac = Hmac(sha256, password);
    const hashLen = 32;
    final blockCount = (keyLength + hashLen - 1) ~/ hashLen;
    final out = Uint8List(blockCount * hashLen);

    for (var block = 1; block <= blockCount; block++) {
      final initialInput = Uint8List(salt.length + 4)
        ..setRange(0, salt.length, salt)
        ..[salt.length] = (block >> 24) & 0xff
        ..[salt.length + 1] = (block >> 16) & 0xff
        ..[salt.length + 2] = (block >> 8) & 0xff
        ..[salt.length + 3] = block & 0xff;

      var u = hmac.convert(initialInput).bytes;
      final t = Uint8List.fromList(u);

      for (var i = 1; i < iterations; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < hashLen; j++) {
          t[j] ^= u[j];
        }
      }
      out.setRange((block - 1) * hashLen, block * hashLen, t);
    }

    return Uint8List.sublistView(out, 0, keyLength);
  }

  static String _toHex(Uint8List bytes) {
    final sb = StringBuffer();
    for (final b in bytes) {
      sb.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }
}