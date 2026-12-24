import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'logger.dart';

Future<File?> _boxFile(String name, String? dirOverride, {String suffix = ''}) async {
  try {
    final dir = dirOverride ?? (await getApplicationDocumentsDirectory()).path;
    return File('$dir${Platform.pathSeparator}$name.hive$suffix');
  } catch (e) {
    AppLogger.warning('Hive-map bepalen mislukt voor "$name"', error: e);
    return null;
  }
}

/// Standaard IEEE-802.3 CRC32 zoals Hive die op frames toepast.
int _hiveCrc32(Uint8List bytes, int length, {int initialCrc = 0}) {
  var crc = initialCrc ^ 0xffffffff;
  for (var i = 0; i < length; i++) {
    crc ^= bytes[i];
    for (var bit = 0; bit < 8; bit++) {
      if ((crc & 1) != 0) {
        crc = (crc >>> 1) ^ 0xedb88320;
      } else {
        crc = crc >>> 1;
      }
    }
  }
  return (crc ^ 0xffffffff) & 0xffffffff;
}

/// Inspecteert het eerste frame van `<name>.hive` op schijf en geeft `true`
/// terug als het bestand een geldige onversleutelde Hive-box is (CRC met
/// keyCrc=0 klopt, maar CRC met [expectedKeyCrc] niet).
///
/// Door dit vooraf te controleren voorkomen we dat Hive met `crashRecovery`
/// een legacy onversleutelde box afkapt én omzeilen we Hive 2.2.3's bug
/// waarbij een mislukte `openBox` een ongehandelde Completer-fout achterlaat.
Future<bool> isUnencryptedHiveBoxFile(
  String name,
  String? dirOverride,
  int expectedKeyCrc,
) async {
  RandomAccessFile? raf;
  try {
    final f = await _boxFile(name, dirOverride);
    if (f == null || !await f.exists()) return false;
    final fileLen = await f.length();
    if (fileLen < 8) return false;

    raf = await f.open();
    final header = await raf.read(4);
    if (header.length < 4) return false;
    final frameLen = ByteData.sublistView(header).getUint32(0, Endian.little);
    // Maximaal 16 MB veiligheidslimiet voor één frame-check.
    if (frameLen < 8 || frameLen > fileLen || frameLen > 16 * 1024 * 1024) {
      return false;
    }

    await raf.setPosition(0);
    final frameBytes = await raf.read(frameLen);
    if (frameBytes.length < frameLen) return false;

    final storedCrc =
        ByteData.sublistView(frameBytes).getUint32(frameLen - 4, Endian.little);
    final plainCrc = _hiveCrc32(frameBytes, frameLen - 4, initialCrc: 0);
    if (storedCrc != plainCrc) return false;

    final encCrc =
        _hiveCrc32(frameBytes, frameLen - 4, initialCrc: expectedKeyCrc);
    return storedCrc != encCrc;
  } catch (e) {
    AppLogger.warning(
      'Encryptiestatus van Hive-box "$name" controleren mislukt',
      error: e,
    );
    return false;
  } finally {
    try {
      await raf?.close();
    } catch (e) {
      AppLogger.warning('Sluiten van Hive-bestand "$name" mislukt', error: e);
    }
  }
}

/// Grootte van `<dir>/<name>.hive`, of null als die niet bestaat/te lezen is.
Future<int?> boxFileSize(String name, String? dirOverride) async {
  try {
    final f = await _boxFile(name, dirOverride);
    if (f == null || !await f.exists()) return null;
    return await f.length();
  } catch (e) {
    AppLogger.warning('Bestandsgrootte lezen mislukt voor "$name"', error: e);
    return null;
  }
}

/// Maakt vóór een encryptie-migratie een tijdelijke kopie (`<name>.hive.migbak`)
/// zodat een crash midden in de migratie geen data kan kosten.
Future<void> backupBoxFileForMigration(String name, String? dirOverride) async {
  try {
    final src = await _boxFile(name, dirOverride);
    final bak = await _boxFile(name, dirOverride, suffix: '.migbak');
    if (src == null || bak == null || !await src.exists()) return;
    await src.copy(bak.path);
  } catch (e, stack) {
    AppLogger.warning(
      'Tijdelijke migratie-kopie maken mislukt voor "$name"',
      error: e,
      stackTrace: stack,
    );
  }
}

/// Herstelt `<name>.hive` vanuit `<name>.hive.migbak` als een eerdere migratie
/// werd afgebroken nadat het oude bestand al verwijderd was.
Future<void> restoreBoxFileFromMigrationBackupIfNeeded(
  String name,
  String? dirOverride,
) async {
  try {
    final src = await _boxFile(name, dirOverride);
    final bak = await _boxFile(name, dirOverride, suffix: '.migbak');
    if (src == null || bak == null || !await bak.exists()) return;
    final srcExists = await src.exists();
    final srcSize = srcExists ? await src.length() : 0;
    if (!srcExists || srcSize == 0) {
      await bak.copy(src.path);
      AppLogger.warning(
        'Afgebroken encryptie-migratie hersteld vanuit tijdelijke kopie voor "$name"',
      );
    }
    await bak.delete();
  } catch (e, stack) {
    AppLogger.warning(
      'Migratie-herstel controleren mislukt voor "$name"',
      error: e,
      stackTrace: stack,
    );
  }
}

/// Verwijdert de tijdelijke migratie-kopie nadat de versleutelde box veilig
/// is weggeschreven.
Future<void> deleteMigrationBackup(String name, String? dirOverride) async {
  try {
    final bak = await _boxFile(name, dirOverride, suffix: '.migbak');
    if (bak != null && await bak.exists()) {
      await bak.delete();
    }
  } catch (e, stack) {
    AppLogger.warning(
      'Tijdelijke migratie-kopie opruimen mislukt voor "$name"',
      error: e,
      stackTrace: stack,
    );
  }
}
