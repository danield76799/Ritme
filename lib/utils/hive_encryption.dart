import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive/hive.dart';

import 'logger.dart';

/// Beheert de 256-bits AES-sleutel waarmee Hive-boxes lokaal versleuteld worden.
///
/// De sleutel wordt veilig opgeslagen in [FlutterSecureStorage] (Android
/// Keystore / EncryptedSharedPreferences). Op web is er geen hardware-keystore
/// en geeft [loadOrCreateCipher] `null` terug.
class HiveEncryptionService {
  static const String storageKey = 'ritme_hive_encryption_key_v1';
  static const int _keyLengthBytes = 32;

  /// Laadt de bestaande Hive-sleutel uit [FlutterSecureStorage] of maakt er
  /// éénmalig een nieuwe cryptografisch willekeurige 256-bits sleutel voor aan.
  ///
  /// Geeft `null` terug op web of wanneer de native plugin niet beschikbaar is
  /// (bijv. in pure Dart/VM unit-tests). Echte keystore-fouten worden bewust
  /// doorgegeven zodat versleutelde boxes nooit stil onversleuteld worden
  /// geopend en gewist.
  static Future<HiveAesCipher?> loadOrCreateCipher({
    FlutterSecureStorage? storage,
  }) async {
    if (kIsWeb) return null;

    final secureStorage = storage ?? const FlutterSecureStorage();
    try {
      final encoded = await secureStorage.read(key: storageKey);
      if (encoded != null && encoded.isNotEmpty) {
        final decoded = base64Url.decode(encoded);
        if (decoded.length == _keyLengthBytes) {
          return HiveAesCipher(decoded);
        }
        AppLogger.warning(
          'Opgeslagen Hive-sleutel had ongeldige lengte (${decoded.length}), nieuwe sleutel wordt aangemaakt',
        );
      }

      final newKey = Hive.generateSecureKey();
      await secureStorage.write(
        key: storageKey,
        value: base64UrlEncode(newKey),
      );
      AppLogger.info('Nieuwe 256-bits Hive-encryptiesleutel aangemaakt');
      return HiveAesCipher(newKey);
    } on MissingPluginException catch (e) {
      AppLogger.warning(
        'FlutterSecureStorage niet beschikbaar (testomgeving?), Hive blijft onversleuteld',
        error: e,
      );
      return null;
    } catch (e, stackTrace) {
      AppLogger.error(
        'Hive-encryptiesleutel laden/aanmaken mislukt',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }
}
