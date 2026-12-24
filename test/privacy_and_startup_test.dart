import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:ritme/database/hive_database_helper.dart';
import 'package:ritme/service_locator.dart';
import 'package:ritme/services/backup_service.dart';
import 'package:ritme/utils/backup_crypto.dart';

void main() {
  group('1. Play Store test-pincode verwijderd', () {
    test('login_screen.dart bevat geen hardcoded test-pincode 424242 meer', () {
      final code = File('lib/screens/login_screen.dart').readAsStringSync();
      expect(code.contains('playStoreReviewPin'), isFalse);
      expect(code.contains("'424242'"), isFalse);
      expect(code.contains('"424242"'), isFalse);
    });
  });

  group('2. Hive AES-256 versleuteling en automatische migratie', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('ritme_hive_enc_test_');
      Hive.init(tempDir.path);
      HiveDatabaseHelper.debugHiveDir = tempDir.path;
    });

    tearDown(() async {
      await Hive.close();
      HiveDatabaseHelper.debugHiveDir = null;
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('nieuwe boxes worden versleuteld opgeslagen (geen platte tekst op schijf)', () async {
      final key = Hive.generateSecureKey();
      await HiveDatabaseHelper.init(encryptionCipher: HiveAesCipher(key));
      final helper = HiveDatabaseHelper.instance;

      const geheim = 'ZeerGeheimeDagboekNotitie98765';
      await helper.upsertDagboek({'date': '2026-12-24', 'tekst': geheim});
      await helper.insertMedicationConfig('LithiumSpeciaal', '400', 'mg');

      await Hive.close();

      // Controleer dat platte tekst nergens leesbaar in het .hive-bestand staat.
      final dagboekBytes =
          await File('${tempDir.path}/daily_dagboek.hive').readAsBytes();
      final dagboekRaw = latin1.decode(dagboekBytes);
      expect(dagboekRaw.contains(geheim), isFalse);

      // Heropenen met dezelfde sleutel moet alle gegevens netjes teruggeven.
      await HiveDatabaseHelper.init(encryptionCipher: HiveAesCipher(key));
      expect(HiveDatabaseHelper.recoveredBoxes, isEmpty);
      final gelezen = await helper.getDagboek('2026-12-24');
      expect(gelezen?['tekst'], geheim);
      final meds = await helper.getMedicationConfigsAll();
      expect(meds.any((m) => m['naam'] == 'LithiumSpeciaal'), isTrue);
    });

    test('bestaande onversleutelde boxes migreren verliesvrij naar versleuteld', () async {
      // Stap 1: schrijf data onversleuteld (zoals vorige app-versie).
      await HiveDatabaseHelper.init();
      final helper = HiveDatabaseHelper.instance;

      const notitie = 'BestaandeNotitieVoorMigratie4321';
      await helper.upsertDagboek({'date': '2026-12-20', 'tekst': notitie});
      await helper.upsertDailyLog({
        'date': '2026-12-20',
        'wake_time': '07:30',
        'sleep_hours': 7.5,
      });
      await helper.insertMedicationConfig('QuetiapineMigratie', '50', 'mg');
      await helper.insertCrisisPlanSection({
        'section': 'groen',
        'inhoud': 'Rustig blijven',
      });
      await helper.updatePin('1357');

      await Hive.close();

      // Vóór migratie staat de platte tekst op schijf.
      final beforeRaw = latin1.decode(
        await File('${tempDir.path}/daily_dagboek.hive').readAsBytes(),
      );
      expect(beforeRaw.contains(notitie), isTrue);

      // Stap 2: open met 256-bits AES-sleutel -> automatische migratie.
      final key = Hive.generateSecureKey();
      await HiveDatabaseHelper.init(encryptionCipher: HiveAesCipher(key));

      // Geen enkele box mag als beschadigd/hersteld gemarkeerd zijn.
      expect(HiveDatabaseHelper.recoveredBoxes, isEmpty);

      // Alle gegevens moeten 100% behouden zijn.
      expect((await helper.getDagboek('2026-12-20'))?['tekst'], notitie);
      final logs = await helper.getDailyLogs();
      expect(logs.any((l) => l['date'] == '2026-12-20'), isTrue);
      final meds = await helper.getMedicationConfigsAll();
      expect(meds.any((m) => m['naam'] == 'QuetiapineMigratie'), isTrue);
      final crisis = await helper.getCrisisPlan();
      expect(crisis.any((c) => c['inhoud'] == 'Rustig blijven'), isTrue);
      expect(await helper.validateLoginPin('1357'), isNotNull);

      await Hive.close();

      // Ná migratie staat de platte tekst NIET meer op schijf.
      final afterRaw = latin1.decode(
        await File('${tempDir.path}/daily_dagboek.hive').readAsBytes(),
      );
      expect(afterRaw.contains(notitie), isFalse);

      // Opnieuw openen met dezelfde sleutel werkt direct zonder problemen.
      await HiveDatabaseHelper.init(encryptionCipher: HiveAesCipher(key));
      expect(HiveDatabaseHelper.recoveredBoxes, isEmpty);
      expect((await helper.getDagboek('2026-12-20'))?['tekst'], notitie);
    });
  });

  group('3. Back-upversleuteling met wachtwoord (Encrypt-then-MAC)', () {
    test('encrypt en decrypt roundtrip werkt met willekeurige salt/IV', () {
      final plain = Uint8List.fromList(utf8.encode('Ritme testdata €éï — 12345'));
      final env1 = BackupCrypto.encrypt(plain, 'SterkWachtwoord!', iterations: 1000);
      final env2 = BackupCrypto.encrypt(plain, 'SterkWachtwoord!', iterations: 1000);

      expect(BackupCrypto.isEncryptedEnvelope(env1), isTrue);
      expect(env1['salt'], isNot(equals(env2['salt'])));
      expect(env1['ciphertext'], isNot(equals(env2['ciphertext'])));
      expect(env1['mac'], isNot(equals(env2['mac'])));

      final dec1 = BackupCrypto.decrypt(env1, 'SterkWachtwoord!');
      final dec2 = BackupCrypto.decrypt(env2, 'SterkWachtwoord!');
      expect(utf8.decode(dec1), 'Ritme testdata €éï — 12345');
      expect(utf8.decode(dec2), 'Ritme testdata €éï — 12345');
    });

    test('onjuist wachtwoord of gemanipuleerde ciphertext wordt geweigerd', () {
      final plain = Uint8List.fromList(utf8.encode('gevoelige data'));
      final env = BackupCrypto.encrypt(plain, 'GoedWachtwoord', iterations: 1000);

      expect(
        () => BackupCrypto.decrypt(env, 'FoutWachtwoord'),
        throwsA(isA<BackupWrongPasswordException>()),
      );
      expect(
        () => BackupCrypto.decrypt(env, ''),
        throwsA(isA<BackupPasswordRequiredException>()),
      );

      // Manipuleer één byte in ciphertext -> MAC faalt direct.
      final ct = base64Url.decode(env['ciphertext'] as String);
      ct[ct.length - 1] ^= 0xFF;
      final tampered = Map<String, dynamic>.from(env)
        ..['ciphertext'] = base64Url.encode(ct);
      expect(
        () => BackupCrypto.decrypt(tampered, 'GoedWachtwoord'),
        throwsA(isA<BackupWrongPasswordException>()),
      );
    });

    test('BackupService inspectie & herstel met en zonder wachtwoord', () async {
      final dir = await Directory.systemTemp.createTemp('ritme_backup_pw_test_');
      try {
        Hive.init(dir.path);
        HiveDatabaseHelper.debugHiveDir = dir.path;
        await HiveDatabaseHelper.init();
        setDbForTesting(HiveDatabaseHelper.instance);

        const tekst = 'VertrouwelijkeDagboekTekst999';
        await db.upsertDagboek({'date': '2026-12-24', 'tekst': tekst});
        await db.upsertDailyLog({'date': '2026-12-24', 'sleep_hours': 8.0});

        final exported = await BackupService.exportAllData();

        // Versleutelde backup wegschrijven
        final encBytes = BackupService.encodeBackupBytes(
          exported,
          password: 'MijnBackupWachtwoord!',
        );
        final encFile = File('${dir.path}/encrypted_backup.json');
        await encFile.writeAsBytes(encBytes);

        // Platte tekst mag niet in het versleutelde bestand staan
        expect(utf8.decode(encBytes).contains(tekst), isFalse);
        expect(await BackupService.isBackupFileEncrypted(encFile.path), isTrue);

        // Zonder wachtwoord of met fout wachtwoord geweigerd
        await expectLater(
          BackupService.inspectBackupFile(encFile.path),
          throwsA(isA<BackupPasswordRequiredException>()),
        );
        await expectLater(
          BackupService.inspectBackupFile(encFile.path, password: 'verkeerd'),
          throwsA(isA<BackupWrongPasswordException>()),
        );

        // Met juist wachtwoord werkt inspectie en volledig herstel
        final summary = await BackupService.inspectBackupFile(
          encFile.path,
          password: 'MijnBackupWachtwoord!',
        );
        expect(summary['dagboek'], 1);

        await db.clearAllData();
        expect(await db.getDagboek('2026-12-24'), isNull);

        final failures = await BackupService.restoreFromFile(
          encFile.path,
          password: 'MijnBackupWachtwoord!',
        );
        expect(failures, isEmpty);
        expect((await db.getDagboek('2026-12-24'))?['tekst'], tekst);

        // Onversleutelde backup blijft volledig compatibel
        final plainBytes = BackupService.encodeBackupBytes(exported);
        final plainFile = File('${dir.path}/plain_backup.json');
        await plainFile.writeAsBytes(plainBytes);
        expect(await BackupService.isBackupFileEncrypted(plainFile.path), isFalse);
        final plainSummary = await BackupService.inspectBackupFile(plainFile.path);
        expect(plainSummary['dagboek'], 1);
      } finally {
        await Hive.close();
        HiveDatabaseHelper.debugHiveDir = null;
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      }
    });
  });

  group('4. Snellere opstart (niet blokkeren vóór runApp)', () {
    test('runApp draait vóór _initBackgroundServices en alarmherplanning', () {
      final mainCode = File('lib/main.dart').readAsStringSync();
      final runAppIdx = mainCode.indexOf('runApp(const RitmeApp())');
      final bgInitCallIdx = mainCode.indexOf('unawaited(_initBackgroundServices())');
      final rescheduleIdx =
          mainCode.indexOf('rescheduleAllMedicationReminders()');

      expect(runAppIdx, greaterThan(-1));
      expect(bgInitCallIdx, greaterThan(runAppIdx));
      expect(rescheduleIdx, greaterThan(runAppIdx));
    });
  });

  group('5. Geen stille lege catch-blokken in lib/', () {
    test('geen enkel bestand in lib/ bevat nog een leeg catch-blok', () {
      final pattern = RegExp(r'catch\s*\([^)]*\)\s*\{\s*\}');
      final treffers = <String>[];
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final lines = entity.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (pattern.hasMatch(lines[i])) {
            treffers.add('${entity.path}:${i + 1}: ${lines[i].trim()}');
          }
        }
      }
      expect(treffers, isEmpty, reason: 'Lege catch-blokken gevonden:\n${treffers.join('\n')}');
    });
  });
}
