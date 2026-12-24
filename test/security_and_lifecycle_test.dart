import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:ritme/database/hive_database_helper.dart';
import 'package:ritme/utils/security_helper.dart';
import 'package:ritme/widgets/owned_controllers.dart';

void main() {
  group('SecurityHelper', () {
    test('generateSalt levert cryptografisch willekeurige, unieke salts', () {
      final salts = {for (var i = 0; i < 10; i++) SecurityHelper.generateSalt()};
      expect(salts.length, 10);
      for (final salt in salts) {
        final decoded = base64Url.decode(salt);
        expect(decoded.length, 16);
        // Niet alle 16 bytes mogen identiek zijn (zoals bij de oude microsecond-bug).
        expect(decoded.toSet().length, greaterThan(1));
      }
    });

    test('hashPin gebruikt PBKDF2 met unieke salt en verifyPin controleert correct', () {
      final hash1 = SecurityHelper.hashPin('1234');
      final hash2 = SecurityHelper.hashPin('1234');

      expect(SecurityHelper.isModernHash(hash1), isTrue);
      expect(hash1, isNot(equals(hash2)), reason: 'elke hash krijgt een eigen salt');
      expect(hash1.contains('1234'), isFalse);
      expect(SecurityHelper.verifyPin('1234', hash1), isTrue);
      expect(SecurityHelper.verifyPin('1234', hash2), isTrue);
      expect(SecurityHelper.verifyPin('9999', hash1), isFalse);
      expect(SecurityHelper.verifyPin('', hash1), isFalse);
    });

    test('verifyPin ondersteunt legacy SHA-256 hashes', () {
      final legacy = sha256
          .convert(utf8.encode('4321ritme_default_salt_2024'))
          .toString();
      expect(SecurityHelper.isModernHash(legacy), isFalse);
      expect(SecurityHelper.verifyPin('4321', legacy), isTrue);
      expect(SecurityHelper.verifyPin('0000', legacy), isFalse);
    });
  });

  group('HiveDatabaseHelper PIN-opslag en migratie', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('ritme_pin_test_');
      HiveDatabaseHelper.debugHiveDir = tempDir.path;
      Hive.init(tempDir.path);
      await HiveDatabaseHelper.init();
    });

    tearDown(() async {
      await Hive.close();
      HiveDatabaseHelper.debugHiveDir = null;
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('updatePin slaat gehashte PIN op en validateLoginPin verifieert', () async {
      final db = HiveDatabaseHelper.instance;
      await db.updatePin('5678');

      final settings = await db.getSettings();
      final stored = settings?['password_hash']?.toString() ?? '';
      expect(stored, isNot(equals('5678')));
      expect(SecurityHelper.isModernHash(stored), isTrue);

      expect(await db.validateLoginPin('5678'), isNotNull);
      expect(await db.validateLoginPin('0000'), isNull);
    });

    test('legacy plaintext PIN blijft werken en wordt stil gemigreerd naar PBKDF2', () async {
      final db = HiveDatabaseHelper.instance;
      await Hive.box('settings').put('user', {
        'id': 'user',
        'username': 'user',
        'password_hash': '2468',
      });

      final validated = await db.validateLoginPin('2468');
      expect(validated, isNotNull);

      final updated = await db.getSettings();
      final stored = updated?['password_hash']?.toString() ?? '';
      expect(SecurityHelper.isModernHash(stored), isTrue);
      expect(stored, isNot(equals('2468')));
      expect(await db.validateLoginPin('2468'), isNotNull);
      expect(await db.validateLoginPin('1111'), isNull);
    });
  });

  group('OwnedControllers', () {
    testWidgets('disposed alle controllers zodra de widget unmount', (tester) async {
      final c1 = TextEditingController(text: 'a');
      final c2 = TextEditingController(text: 'b');

      await tester.pumpWidget(
        MaterialApp(
          home: OwnedControllers(
            controllers: [c1, c2],
            child: const SizedBox.shrink(),
          ),
        ),
      );

      // Verwijder de widget uit de tree.
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));

      expect(() => c1.addListener(() {}), throwsFlutterError);
      expect(() => c2.addListener(() {}), throwsFlutterError);
    });
  });
}
