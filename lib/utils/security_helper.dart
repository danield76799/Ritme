import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Cryptografische helpers voor PIN-opslag en verificatie.
///
/// Gebruikt PBKDF2-HMAC-SHA256 met een cryptografisch willekeurige salt via
/// `Random.secure()` en constante-tijd vergelijking. Opgeslagen hashes volgen
/// het zelfbeschrijvende formaat:
/// `pbkdf2_sha256$<iteraties>$<base64UrlSalt>$<base64UrlHash>`
class SecurityHelper {
  static const String _scheme = 'pbkdf2_sha256';

  /// Standaard aantal PBKDF2-iteraties (50.000: vlot op mobiel, sterk tegen
  /// offline brute-force op 4-6 cijferige PIN's).
  static const int defaultIterations = 50000;

  static const int _saltBytes = 16;
  static const int _keyBytes = 32;

  /// Instelling-sleutels die aan authenticatie/beveiliging gekoppeld zijn en
  /// nooit in een backup-export mogen belanden.
  static const Set<String> sensitiveSettingsKeys = {
    'password_hash',
    'pin_salt',
    'pin_failed_attempts',
    'pin_locked_until',
  };

  /// Retourneert een kopie van [settings] zonder gevoelige PIN-/lockoutvelden.
  static Map<String, dynamic> stripSensitiveSettings(
    Map<String, dynamic> settings,
  ) {
    final copy = Map<String, dynamic>.from(settings);
    for (final key in sensitiveSettingsKeys) {
      copy.remove(key);
    }
    return copy;
  }

  /// Genereer een cryptografisch willekeurige salt (base64Url).
  static String generateSalt({int length = _saltBytes}) {
    final rng = Random.secure();
    final bytes = Uint8List.fromList(
      List<int>.generate(length, (_) => rng.nextInt(256)),
    );
    return base64Url.encode(bytes);
  }

  /// Maak een opgeslagen PBKDF2-HMAC-SHA256 hash met verse random salt.
  static String createPinHash(
    String pin, {
    int iterations = defaultIterations,
    String? salt,
  }) {
    final effectiveSalt = salt ?? generateSalt();
    final derived = _pbkdf2HmacSha256(
      utf8.encode(pin),
      utf8.encode(effectiveSalt),
      iterations,
      _keyBytes,
    );
    return '$_scheme\$$iterations\$$effectiveSalt\$${base64Url.encode(derived)}';
  }

  /// Controleert of [stored] al een gehashte PIN in het huidige formaat is
  /// (in tegenstelling tot een legacy platte-tekst PIN).
  static bool isHashedPin(String? stored) {
    if (stored == null) return false;
    final parts = stored.split('\$');
    return parts.length == 4 &&
        parts[0] == _scheme &&
        (int.tryParse(parts[1]) ?? 0) > 0 &&
        parts[2].isNotEmpty &&
        parts[3].isNotEmpty;
  }

  /// Verifieer een PIN tegen een opgeslagen PBKDF2-hash in constante tijd.
  static bool verifyPin(String pin, String storedHash) {
    if (!isHashedPin(storedHash)) return false;
    final parts = storedHash.split('\$');
    final iterations = int.tryParse(parts[1]);
    if (iterations == null || iterations <= 0) return false;
    final salt = parts[2];
    final expectedHash = parts[3];
    final derived = _pbkdf2HmacSha256(
      utf8.encode(pin),
      utf8.encode(salt),
      iterations,
      _keyBytes,
    );
    return constantTimeEquals(base64Url.encode(derived), expectedHash);
  }

  /// Constante-tijd vergelijking van twee strings op byte-niveau.
  static bool constantTimeEquals(String a, String b) {
    final bytesA = utf8.encode(a);
    final bytesB = utf8.encode(b);
    var diff = bytesA.length ^ bytesB.length;
    final maxLen = bytesA.length > bytesB.length ? bytesA.length : bytesB.length;
    for (var i = 0; i < maxLen; i++) {
      final x = i < bytesA.length ? bytesA[i] : 0;
      final y = i < bytesB.length ? bytesB[i] : 0;
      diff |= x ^ y;
    }
    return diff == 0;
  }

  /// RFC 2898 PBKDF2 met HMAC-SHA256.
  static Uint8List _pbkdf2HmacSha256(
    List<int> password,
    List<int> salt,
    int iterations,
    int keyLength,
  ) {
    final hmac = Hmac(sha256, password);
    const hashLen = 32; // SHA-256 output in bytes
    final blocks = (keyLength + hashLen - 1) ~/ hashLen;
    final output = BytesBuilder(copy: false);

    for (var blockIndex = 1; blockIndex <= blocks; blockIndex++) {
      final saltWithIndex = Uint8List(salt.length + 4)
        ..setRange(0, salt.length, salt)
        ..[salt.length] = (blockIndex >> 24) & 0xff
        ..[salt.length + 1] = (blockIndex >> 16) & 0xff
        ..[salt.length + 2] = (blockIndex >> 8) & 0xff
        ..[salt.length + 3] = blockIndex & 0xff;

      var u = hmac.convert(saltWithIndex).bytes;
      final t = Uint8List.fromList(u);

      for (var i = 1; i < iterations; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < hashLen; j++) {
          t[j] ^= u[j];
        }
      }
      output.add(t);
    }

    return Uint8List.sublistView(output.toBytes(), 0, keyLength);
  }
}