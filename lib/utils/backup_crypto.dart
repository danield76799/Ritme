import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:hive/hive.dart';

import 'security_helper.dart';

/// Wordt gegooid wanneer een backupbestand versleuteld is maar er geen
/// wachtwoord werd opgegeven.
class BackupPasswordRequiredException implements Exception {
  const BackupPasswordRequiredException();

  @override
  String toString() => 'BackupPasswordRequiredException: wachtwoord vereist';
}

/// Wordt gegooid wanneer het opgegeven wachtwoord onjuist is of het
/// versleutelde backupbestand beschadigd/aangepast is.
class BackupWrongPasswordException implements Exception {
  const BackupWrongPasswordException();

  @override
  String toString() =>
      'BackupWrongPasswordException: onjuist wachtwoord of beschadigd bestand';
}

/// Geauthenticeerde encryptie (Encrypt-then-MAC) voor wachtwoordbeveiligde
/// Ritme-backups:
/// - Sleutelafleiding: PBKDF2-HMAC-SHA256 (64 bytes: 32B AES-key + 32B MAC-key)
/// - Versleuteling: AES-256-CBC met PKCS7-padding en willekeurige 16-byte IV
/// - Integriteit/authenticatie: HMAC-SHA256 over versie, iteraties, salt, IV en
///   ciphertext, geverifieerd in constante tijd vóór decryptie.
class BackupCrypto {
  static const int currentVersion = 1;
  static const String markerKey = 'ritme_encrypted_backup';
  static const int defaultIterations = SecurityHelper.defaultIterations;
  static const int _saltBytes = 16;

  /// Geeft `true` als een gedecodeerde JSON-map een versleutelde Ritme-backup
  /// is.
  static bool isEncryptedEnvelope(Object? decoded) {
    return decoded is Map && decoded[markerKey] == true;
  }

  /// Versleutelt [plaintext] met [password] en levert een JSON-envelop op.
  static Map<String, dynamic> encrypt(
    Uint8List plaintext,
    String password, {
    int iterations = defaultIterations,
  }) {
    if (password.isEmpty) {
      throw ArgumentError('Wachtwoord mag niet leeg zijn');
    }

    final rng = Random.secure();
    final saltBytes = Uint8List.fromList(
      List<int>.generate(_saltBytes, (_) => rng.nextInt(256)),
    );

    final derived = SecurityHelper.pbkdf2HmacSha256(
      utf8.encode(password),
      saltBytes,
      iterations,
      64,
    );
    final encKey = Uint8List.sublistView(derived, 0, 32);
    final macKey = Uint8List.sublistView(derived, 32, 64);

    final cipher = HiveAesCipher(encKey);
    final outBuf = Uint8List(cipher.maxEncryptedSize(plaintext));
    final written = cipher.encrypt(plaintext, 0, plaintext.length, outBuf, 0);
    final ivAndCiphertext = Uint8List.sublistView(outBuf, 0, written);

    final macBytes = _computeMac(
      macKey: macKey,
      version: currentVersion,
      iterations: iterations,
      saltBytes: saltBytes,
      ivAndCiphertext: ivAndCiphertext,
    );

    return <String, dynamic>{
      markerKey: true,
      'version': currentVersion,
      'kdf': 'pbkdf2_hmac_sha256',
      'iterations': iterations,
      'cipher': 'aes_256_cbc_hmac_sha256',
      'salt': base64Url.encode(saltBytes),
      'ciphertext': base64Url.encode(ivAndCiphertext),
      'mac': base64Url.encode(macBytes),
    };
  }

  /// Verifieert de MAC en ontsleutelt een JSON-envelop met [password].
  ///
  /// Gooit [BackupPasswordRequiredException] als [password] leeg is, of
  /// [BackupWrongPasswordException] bij een onjuist wachtwoord of gewijzigde
  /// gegevens.
  static Uint8List decrypt(Map<String, dynamic> envelope, String password) {
    if (password.isEmpty) {
      throw const BackupPasswordRequiredException();
    }
    final version = envelope['version'];
    final iterations = envelope['iterations'];
    final saltStr = envelope['salt'];
    final ciphertextStr = envelope['ciphertext'];
    final macStr = envelope['mac'];

    if (version != currentVersion ||
        iterations is! int ||
        iterations <= 0 ||
        saltStr is! String ||
        ciphertextStr is! String ||
        macStr is! String) {
      throw const FormatException('Ongeldige versleutelde backup-envelop');
    }

    final Uint8List saltBytes;
    final Uint8List ivAndCiphertext;
    try {
      saltBytes = Uint8List.fromList(base64Url.decode(saltStr));
      ivAndCiphertext = Uint8List.fromList(base64Url.decode(ciphertextStr));
    } catch (_) {
      throw const FormatException('Ongeldige base64 in backup-envelop');
    }

    // Minimaal 16 bytes IV + 16 bytes (1 AES-blok) en veelvoud van 16 bytes.
    if (ivAndCiphertext.length < 32 || (ivAndCiphertext.length - 16) % 16 != 0) {
      throw const FormatException('Ongeldige ciphertext-lengte');
    }

    final derived = SecurityHelper.pbkdf2HmacSha256(
      utf8.encode(password),
      saltBytes,
      iterations,
      64,
    );
    final encKey = Uint8List.sublistView(derived, 0, 32);
    final macKey = Uint8List.sublistView(derived, 32, 64);

    final expectedMac = _computeMac(
      macKey: macKey,
      version: version,
      iterations: iterations,
      saltBytes: saltBytes,
      ivAndCiphertext: ivAndCiphertext,
    );
    final expectedMacStr = base64Url.encode(expectedMac);
    if (!SecurityHelper.constantTimeEquals(expectedMacStr, macStr)) {
      throw const BackupWrongPasswordException();
    }

    try {
      final cipher = HiveAesCipher(encKey);
      final outBuf = Uint8List(ivAndCiphertext.length - 16);
      final plainLen = cipher.decrypt(
        ivAndCiphertext,
        0,
        ivAndCiphertext.length,
        outBuf,
        0,
      );
      return Uint8List.sublistView(outBuf, 0, plainLen);
    } catch (_) {
      throw const BackupWrongPasswordException();
    }
  }

  static List<int> _computeMac({
    required Uint8List macKey,
    required int version,
    required int iterations,
    required Uint8List saltBytes,
    required Uint8List ivAndCiphertext,
  }) {
    final macInput = BytesBuilder(copy: false)
      ..add(utf8.encode('ritme-backup-v$version|$iterations|'))
      ..add(saltBytes)
      ..add(ivAndCiphertext);
    return Hmac(sha256, macKey).convert(macInput.toBytes()).bytes;
  }
}
