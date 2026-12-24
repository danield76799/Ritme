import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:ritme/database/hive_database_helper.dart';
import 'package:ritme/service_locator.dart';
import 'package:ritme/services/backup_service.dart';
import 'package:ritme/utils/pin_lockout.dart';
import 'package:ritme/utils/security_helper.dart';

void main() {
  group('SecurityHelper (PBKDF2-HMAC-SHA256)', () {
    test('generateSalt levert unieke random salts op', () {
      final salts = List.generate(10, (_) => SecurityHelper.generateSalt());
      expect(salts.toSet().length, 10);
      for (final s in salts) {
        expect(s.length, greaterThanOrEqualTo(20));
      }
    });

    test('createPinHash hasht met unieke salt en verifyPin controleert correct', () {
      final h1 = SecurityHelper.createPinHash('1357', iterations: 1000);
      final h2 = SecurityHelper.createPinHash('1357', iterations: 1000);

      expect(SecurityHelper.isHashedPin(h1), isTrue);
      expect(h1, isNot(contains('1357')));
      expect(h1, isNot(equals(h2)), reason: 'elke hash krijgt een eigen random salt');

      expect(SecurityHelper.verifyPin('1357', h1), isTrue);
      expect(SecurityHelper.verifyPin('1357', h2), isTrue);
      expect(SecurityHelper.verifyPin('1358', h1), isFalse);
      expect(SecurityHelper.verifyPin('1357', '1357'), isFalse);
      expect(SecurityHelper.verifyPin('1357', 'pbkdf2_sha256\$0\$salt\$hash'), isFalse);
    });

    test('constantTimeEquals onderscheidt gelijke en ongelijke strings', () {
      expect(SecurityHelper.constantTimeEquals('abc123', 'abc123'), isTrue);
      expect(SecurityHelper.constantTimeEquals('abc123', 'abc124'), isFalse);
      expect(SecurityHelper.constantTimeEquals('abc', 'abcd'), isFalse);
    });

    test('stripSensitiveSettings verwijdert PIN- en lockout-velden zonder mutatie', () {
      final orig = <String, dynamic>{
        'username': 'Daan',
        'password_hash': 'pbkdf2_sha256\$1000\$s\$h',
        'pin_salt': 's',
        'pin_failed_attempts': 3,
        'pin_locked_until': '2026-12-24T12:00:00',
        'target_slaap': '23:00',
      };
      final stripped = SecurityHelper.stripSensitiveSettings(orig);
      expect(stripped.containsKey('password_hash'), isFalse);
      expect(stripped.containsKey('pin_salt'), isFalse);
      expect(stripped.containsKey('pin_failed_attempts'), isFalse);
      expect(stripped.containsKey('pin_locked_until'), isFalse);
      expect(stripped['username'], 'Daan');
      expect(stripped['target_slaap'], '23:00');
      // Originele map blijft ongewijzigd.
      expect(orig.containsKey('password_hash'), isTrue);
    });
  });

  group('Hive PIN-opslag, legacy-migratie en backup-stripping', () {
    setUpAll(() async {
      final dir = await Directory.systemTemp.createTemp('ritme_security_test');
      Hive.init(dir.path);
      for (final naam in HiveDatabaseHelper.alleBoxNamen) {
        if (!Hive.isBoxOpen(naam)) await Hive.openBox(naam);
      }
      setDbForTesting(HiveDatabaseHelper.instance);
    });

    setUp(() async {
      await HiveDatabaseHelper.instance.clearAllData();
    });

    test('updatePin slaat een PBKDF2-hash op (geen platte tekst) en valideert juist', () async {
      final db = HiveDatabaseHelper.instance;
      await db.updatePin('2580');

      final raw = (await db.getSettings())?['password_hash']?.toString();
      expect(raw, isNotNull);
      expect(raw, isNot('2580'));
      expect(SecurityHelper.isHashedPin(raw), isTrue);

      expect(await db.validateLoginPin('2580'), isNotNull);
      expect(await db.validateLoginPin('0000'), isNull);
    });

    test('legacy platte-tekst PIN logt in en migreert direct naar PBKDF2-hash', () async {
      final db = HiveDatabaseHelper.instance;
      await Hive.box('settings').put('user', {
        'id': 'user',
        'username': 'Daan',
        'password_hash': '4321',
      });

      // Foute PIN mag niet inloggen en niet migreren.
      expect(await db.validateLoginPin('9999'), isNull);
      expect((await db.getSettings())?['password_hash'], '4321');

      // Juiste PIN logt in én vervangt platte tekst op schijf door PBKDF2.
      final res = await db.validateLoginPin('4321');
      expect(res, isNotNull);

      final upgraded = (await db.getSettings())?['password_hash']?.toString();
      expect(upgraded, isNot('4321'));
      expect(SecurityHelper.isHashedPin(upgraded), isTrue);
      expect(await db.validateLoginPin('4321'), isNotNull);
    });

    test('backup-export stript PIN/lockout en restore behoudt lokale PIN', () async {
      final db = HiveDatabaseHelper.instance;
      await db.updateSettingsMap({
        'username': 'Daan',
        'target_slaap': '23:00',
        PinLockout.failedAttemptsKey: 3,
        PinLockout.lockedUntilKey: '2026-12-24T12:00:00',
      });
      await db.updatePin('1357');
      await Hive.box('settings').put('onboarding_done', true);

      final exported = await BackupService.exportAllData();
      final exportedJson = jsonEncode(exported);
      expect(exportedJson.contains('password_hash'), isFalse);
      expect(exportedJson.contains('pin_failed_attempts'), isFalse);
      expect(exportedJson.contains('pin_locked_until'), isFalse);
      expect(exportedJson.contains('1357'), isFalse);

      // Ook HiveDatabaseHelper.exportDatabaseToJson mag geen PIN exporteren.
      final legacyExport = await db.exportDatabaseToJson();
      expect(legacyExport.contains('password_hash'), isFalse);

      // Simuleer een oude backup met een oude platte-tekst PIN en herstel die
      // op een toestel dat al een eigen gehashte PIN ('1357') heeft.
      final backupData = Map<String, dynamic>.from(exported['data'] as Map);
      final oldSettings = Map<String, dynamic>.from(backupData['settings'] as Map);
      oldSettings['user'] = {
        'id': 'user',
        'username': 'Hersteld',
        'password_hash': '9999',
      };
      backupData['settings'] = oldSettings;
      backupData['sqlite_settings'] = {
        'id': 'user',
        'username': 'Hersteld',
        'password_hash': '9999',
      };
      exported['data'] = backupData;

      final failures = await BackupService.restoreFromData(exported);
      expect(failures, isEmpty);

      // Gebruikersnaam is hersteld, maar de lokale PIN ('1357') blijft leidend.
      final after = await db.getSettings();
      expect(after?['username'], 'Hersteld');
      expect(await db.validateLoginPin('1357'), isNotNull);
      expect(await db.validateLoginPin('9999'), isNull);
    });
  });

  group('PinLockout en AppLockGuard', () {
    test('oplopende wachttijd vanaf 5e foute poging', () {
      expect(PinLockout.lockoutDurationForAttempts(1), Duration.zero);
      expect(PinLockout.lockoutDurationForAttempts(4), Duration.zero);
      expect(PinLockout.lockoutDurationForAttempts(5), const Duration(seconds: 30));
      expect(PinLockout.lockoutDurationForAttempts(6), const Duration(minutes: 2));
      expect(PinLockout.lockoutDurationForAttempts(7), const Duration(minutes: 5));
      expect(PinLockout.lockoutDurationForAttempts(8), const Duration(minutes: 15));
      expect(PinLockout.lockoutDurationForAttempts(20), const Duration(minutes: 15));
    });

    test('remainingLockout en computeFailure berekenen resterende wachttijd', () {
      final t0 = DateTime(2026, 12, 24, 10, 0, 0);
      final f5 = PinLockout.computeFailure({PinLockout.failedAttemptsKey: 4}, t0);
      expect(f5.attempts, 5);
      expect(f5.lockoutDuration, const Duration(seconds: 30));
      expect(f5.lockedUntil, DateTime(2026, 12, 24, 10, 0, 30));

      final settings = {
        PinLockout.failedAttemptsKey: f5.attempts,
        PinLockout.lockedUntilKey: f5.lockedUntil!.toIso8601String(),
      };
      expect(
        PinLockout.remainingLockout(settings, t0.add(const Duration(seconds: 10))),
        const Duration(seconds: 20),
      );
      expect(
        PinLockout.remainingLockout(settings, t0.add(const Duration(seconds: 31))),
        Duration.zero,
      );
    });

    test('AppLockGuard.shouldLockOnResume vergrendelt pas na 5 minuten achtergrond', () {
      final paused = DateTime(2026, 12, 24, 10, 0, 0);

      // Korter dan 5 min → niet vergrendelen.
      expect(
        AppLockGuard.shouldLockOnResume(
          pausedAt: paused,
          now: paused.add(const Duration(minutes: 4, seconds: 59)),
          unlocked: true,
          lockScreenVisible: false,
        ),
        isFalse,
      );

      // Exact 5 min → wel vergrendelen.
      expect(
        AppLockGuard.shouldLockOnResume(
          pausedAt: paused,
          now: paused.add(const Duration(minutes: 5)),
          unlocked: true,
          lockScreenVisible: false,
        ),
        isTrue,
      );

      // Niet vergrendelen als gebruiker nog niet ingelogd was of al op lockscreen zit.
      expect(
        AppLockGuard.shouldLockOnResume(
          pausedAt: paused,
          now: paused.add(const Duration(minutes: 10)),
          unlocked: false,
          lockScreenVisible: false,
        ),
        isFalse,
      );
      expect(
        AppLockGuard.shouldLockOnResume(
          pausedAt: paused,
          now: paused.add(const Duration(minutes: 10)),
          unlocked: true,
          lockScreenVisible: true,
        ),
        isFalse,
      );
    });

    test('Android MainActivity zet FLAG_SECURE voor schermprivacy', () {
      final kt = File(
        'android/app/src/main/kotlin/com/ritme/ritme/v2/MainActivity.kt',
      ).readAsStringSync();
      expect(kt.contains('WindowManager.LayoutParams.FLAG_SECURE'), isTrue);
    });
  });
}
