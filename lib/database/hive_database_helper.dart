import 'dart:convert';
import 'package:hive/hive.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../utils/logger.dart';
import '../utils/hive_repair.dart';
import '../utils/security_helper.dart';
import 'database_repository.dart';


part 'hive_daily_logs.dart';
part 'hive_medication.dart';
part 'hive_tracking.dart';
part 'hive_clinical.dart';

const String _settingsBox = 'settings';
const String _dailyLogsBox = 'daily_logs';
const String _srmActivitiesBox = 'srm_activities';
const String _medicationConfigBox = 'medication_config';
const String _medicationIntakeBox = 'medication_intake';
const String _medicationScheduleBox = 'medication_schedule';
const String _lifeEventsBox = 'life_events';
const String _weightLogsBox = 'weight_logs';
const String _medicalAppointmentsBox = 'medical_appointments';
const String _crisisPlanBox = 'crisis_plan';
const String _prodromalChecklistBox = 'prodromal_checklist';
const String _prodromalLogsBox = 'prodromal_logs';
const String _episodeLogsBox = 'episode_logs';
const String _moodAssessmentBox = 'mood_assessment';
const String _dagboekBoxName = 'daily_dagboek';

/// Gedeelde basis met alle Hive-boxgetters en sleutel-helpers voor de
/// domein-mixins van [HiveDatabaseHelper].
abstract class _HiveBase implements DatabaseRepository {
  Box get _settings => Hive.box(_settingsBox);
  Box get _dailyLogs => Hive.box(_dailyLogsBox);
  Box get _srmActivities => Hive.box(_srmActivitiesBox);
  Box get _medicationConfig => Hive.box(_medicationConfigBox);
  Box get _medicationIntake => Hive.box(_medicationIntakeBox);
  Box get _medicationSchedule => Hive.box(_medicationScheduleBox);
  Box get _lifeEvents => Hive.box(_lifeEventsBox);
  Box get _weightLogs => Hive.box(_weightLogsBox);
  Box get _medicalAppointments => Hive.box(_medicalAppointmentsBox);
  Box get _crisisPlan => Hive.box(_crisisPlanBox);
  Box get _prodromalChecklist => Hive.box(_prodromalChecklistBox);
  Box get _prodromalLogs => Hive.box(_prodromalLogsBox);
  Box get _episodeLogs => Hive.box(_episodeLogsBox);
  Box get _moodAssessment => Hive.box(_moodAssessmentBox);
  Box get _dagboekBox => Hive.box(_dagboekBoxName);

  /// Unieke sleutel voor een nieuwe Hive-rij.
  ///
  /// Eerder gebruikten meerdere writers `DateTime.now().millisecondsSinceEpoch
  /// % 1000000`. Die modulo-bezetting herhaalt zich elke 1.000.000 ms (16 min
  /// 40 s), dus twee rijen die binnen dat venster werden geschreven kregen
  /// DEZELFDE sleutel en de tweede overschreef de eerste — stil dataverlies.
  /// Gemeten: 30 dagen innames wegschrijven liet 15 rijen over.
  ///
  /// Het bereik MOET klein blijven: de config-id wordt doorgegeven aan
  /// `notification_helper` als `(id % 90000) + 10000` voor de Android-melding,
  /// en het oude commentaar waarschuwde al voor 32-bit overflow. Daarom geen
  /// tijdstempel in milliseconden (13 cijfers) maar een teller die aansluit op
  /// het hoogste id dat al in de box staat: monotoon, dus nooit een botsing,
  /// en niet groter dan nodig.
  int _nieuweSleutel(Box box, {String? seed}) {
    int hoogste = 0;
    for (final k in box.keys) {
      final n = k is int ? k : int.tryParse(k.toString()) ?? 0;
      if (n > hoogste) hoogste = n;
    }
    if (hoogste > 0) return hoogste + 1;
    // Lege box: zaai met een tijdstempel binnen het oude bereik.
    if (seed != null) {
      final n = int.tryParse(seed) ?? 0;
      if (n > 0) return n;
    }
    return DateTime.now().millisecondsSinceEpoch % 1000000;
  }

  /// De werkelijke Hive-sleutel van een medicatie-config.
  ///
  /// Hive-sleutels kunnen int óf String zijn: de backup-restore schrijft de
  /// box-entries letterlijk terug met `box.put(key.toString(), ...)`, dus een
  /// herstelde entry staat onder een string-sleutel. Wie blind `get(id)` met
  /// een int doet (of `put(id, ...)`) werkt dan OP DE VERKEERDE SLEUTEL: de
  /// originele string-entry blijft onveranderd bestaan en er ontstaat een
  /// tweede, nieuwe int-entry naast. Gevolg: na een restore toont de app
  /// elke medicatie dubbel en werkt de verwijderknop niet meer (hij update
  /// alleen de nieuwe int-entry; de zichtbare string-entry blijft staan).
  dynamic _configKey(int id) {
    if (_medicationConfig.containsKey(id)) return id;
    final s = id.toString();
    if (_medicationConfig.containsKey(s)) return s;
    return id; // afwezige entry: int-sleutel (historisch gedrag)
  }
}

class HiveDatabaseHelper extends _HiveBase
    with
        _HiveDailyLogsMixin,
        _HiveMedicationMixin,
        _HiveTrackingMixin,
        _HiveClinicalMixin {
  static final HiveDatabaseHelper instance = HiveDatabaseHelper._init();
  HiveDatabaseHelper._init();

  /// Namen van boxes die na een corrupt bestand opnieuw zijn aangemaakt.
  /// De UI gebruikt dit om de gebruiker te waarschuwen en een restore aan te
  /// bieden. Wordt geleegd bij elke init().
  static final List<String> recoveredBoxes = [];

  static const List<String> _alleBoxes = [
    _settingsBox,
    _dailyLogsBox,
    _srmActivitiesBox,
    _medicationConfigBox,
    _medicationIntakeBox,
    _medicationScheduleBox,
    _lifeEventsBox,
    _weightLogsBox,
    _medicalAppointmentsBox,
    _crisisPlanBox,
    _prodromalChecklistBox,
    _prodromalLogsBox,
    _episodeLogsBox,
    _dagboekBoxName,
    _moodAssessmentBox,
  ];

  /// Alle Hive-boxnamen (één bron van waarheid voor backup en tests).
  static List<String> get alleBoxNamen => List.unmodifiable(_alleBoxes);

  /// Alleen voor tests: overschrijf de map waarin naar box-bestanden wordt
  /// gekeken (standaard: app-documentmap via path_provider).
  static String? debugHiveDir;

  /// Opent een box veilig. Hive kapt bij corruptie zelf de kapotte staart af
  /// (crashRecovery); wij detecteren dat achteraf via een kleinere
  /// bestandsgrootte en melden het in [recoveredBoxes] zodat de UI de
  /// gebruiker kan waarschuwen en een backup-restore kan aanbieden.
  /// Alleen als openen helemaal mislukt, wordt de box geleegd — liever een
  /// lege box dan een app die niet meer start.
  static bool _compactionStrategy(int entries, int deletedEntries) =>
      deletedEntries > 20 && deletedEntries > entries * 0.1;

  static Future<void> _openBoxVeilig(
    String name, {
    HiveCipher? encryptionCipher,
  }) async {
    await restoreBoxFileFromMigrationBackupIfNeeded(name, debugHiveDir);
    final before = await boxFileSize(name, debugHiveDir);
    // Hive compacteert standaard pas bij >15% dode ruimte én >60 records.
    // Wij verwijderen relatief veel (soft-delete van medicatie/kaarten),
    // dus compacteren we eerder (10% en >20 records) om de box klein te
    // houden en starts snel te houden.
    const compaction = _compactionStrategy;

    if (encryptionCipher != null &&
        await isUnencryptedHiveBoxFile(
          name,
          debugHiveDir,
          encryptionCipher.calculateKeyCrc(),
        )) {
      // Bestaande onversleutelde box van een eerdere app-versie: lees alle
      // records veilig in, maak een tijdelijke back-upkopie en schrijf ze
      // verliesvrij terug in een AES-256 versleutelde box.
      final plainBox = await Hive.openBox(
        name,
        compactionStrategy: compaction,
      );
      final snapshot = Map<dynamic, dynamic>.from(plainBox.toMap());
      await plainBox.close();
      await backupBoxFileForMigration(name, debugHiveDir);
      await Hive.deleteBoxFromDisk(name);
      final encBox = await Hive.openBox(
        name,
        encryptionCipher: encryptionCipher,
        compactionStrategy: compaction,
      );
      if (snapshot.isNotEmpty) {
        await encBox.putAll(snapshot);
        await encBox.flush();
      }
      await deleteMigrationBackup(name, debugHiveDir);
      AppLogger.info(
        'Hive-box "$name" gemigreerd naar versleutelde opslag (${snapshot.length} items)',
      );
      return;
    }

    try {
      await Hive.openBox(
        name,
        encryptionCipher: encryptionCipher,
        compactionStrategy: compaction,
      );
    } catch (e, stack) {
      AppLogger.error('Hive-box "$name" onherstelbaar beschadigd — wordt geleegd',
          error: e, stackTrace: stack);
      recoveredBoxes.add(name);
      try {
        await Hive.deleteBoxFromDisk(name);
      } catch (delError, delStack) {
        AppLogger.warning(
          'Beschadigde Hive-box "$name" verwijderen van schijf mislukt',
          error: delError,
          stackTrace: delStack,
        );
      }
      await Hive.openBox(
        name,
        encryptionCipher: encryptionCipher,
        compactionStrategy: compaction,
      );
      return;
    }
    final after = await boxFileSize(name, debugHiveDir);
    if (before != null && after != null && after < before) {
      recoveredBoxes.add(name); // Hive heeft een corrupte staart afgekapt
    }
  }

  static Future<void> init({HiveCipher? encryptionCipher}) async {
    if (Hive.isBoxOpen(_settingsBox)) return; // Already initialized
    recoveredBoxes.clear();
    for (final box in _alleBoxes) {
      await _openBoxVeilig(box, encryptionCipher: encryptionCipher);
    }
    // Seed default prodromal checklist if empty
    final h = HiveDatabaseHelper.instance;
    await h._seedProdromalChecklistIfEmpty();
    // Normaliseer medicatie-sleutels (string -> int), vóór de migraties
    final hNorm = HiveDatabaseHelper.instance;
    await hNorm.normaliseerMedicationConfigSleutels();
    // Migreer oude p_scores (eenmalig)
    final h2 = HiveDatabaseHelper.instance;
    await h2.migrateOldPScores();
    // Ruim de dubbele slaaprijen op die de oude insertSleepLog opstapelde
    // (eenmalig; laat per datum één rij staan).
    final h3 = HiveDatabaseHelper.instance;
    await h3.migrateDubbeleSlaaprijen();
    // Voeg dubbele medicatie-configs samen (zelfde naam → één rij op de
    // oudste id), zodat intake-rijen weer aan precies één config hangen.
    final h4 = HiveDatabaseHelper.instance;
    await h4.migrateDubbeleMedicatieConfigs();
  }


  // ===================
  // SETTINGS
  // ===================
  
  @override
  Future<Map<String, dynamic>?> getSettings() async {
    final data = _settings.get('user');
    if (data == null) return null;
    final map = Map<String, dynamic>.from(data);
    if (!map.containsKey('id')) {
      map['id'] = 'user';
    }
    // Ensure all values are properly typed
    final cleanMap = <String, dynamic>{};
    map.forEach((key, value) {
      cleanMap[key] = value?.toString() ?? value;
    });
    return cleanMap;
  }

  @override
  Future<int> insertSettings(Map<String, dynamic> settings) async {
    final cleanData = <String, dynamic>{};
    settings.forEach((key, value) {
      cleanData[key] = value?.toString() ?? value;
    });
    cleanData['id'] = 'user';
    await _settings.put('user', cleanData);
    return 1;
  }

  @override
  Future<int> updateSettings(String username, Map<String, dynamic> settings) async {
    final cleanData = <String, dynamic>{};
    settings.forEach((key, value) {
      cleanData[key] = value?.toString() ?? value;
    });
    cleanData['id'] = username;
    await _settings.put(username, cleanData);
    return 1;
  }

  @override
  Future<int> updateSettingsMap(Map<String, dynamic> settings) async {
    final cleanData = <String, dynamic>{};
    settings.forEach((key, value) {
      cleanData[key] = value?.toString() ?? value;
    });
    cleanData['id'] = 'user';
    await _settings.put('user', cleanData);
    return 1;
  }

  @override
  Future<int> updateBiometricEnabled(bool enabled) async {
    final existing = await getSettings() ?? <String, dynamic>{'id': 'user'};
    existing['biometric_enabled'] = enabled ? '1' : '0';
    await _settings.put('user', existing);
    return 1;
  }

  @override
  Future<bool> hasPinSet() async {
    final settings = await getSettings();
    final stored = settings?['password_hash']?.toString();
    return stored != null && stored.isNotEmpty;
  }

  @override
  Future<bool> updatePin(String pin) async {
    final hash = SecurityHelper.createPinHash(pin);
    final existing = await getSettings();
    if (existing != null) {
      final updated = Map<String, dynamic>.from(existing);
      updated['password_hash'] = hash;
      updated.remove('pin_failed_attempts');
      updated.remove('pin_locked_until');
      await _settings.put('user', updated);
    } else {
      await _settings.put('user', {'id': 'user', 'username': 'user', 'password_hash': hash});
    }
    return true;
  }

  @override
  Future<Map<String, dynamic>?> validateLoginPin(String pin) async {
    final settings = await getSettings();
    final stored = settings?['password_hash']?.toString();
    if (settings == null || stored == null || stored.isEmpty) {
      return null;
    }

    if (SecurityHelper.isHashedPin(stored)) {
      return SecurityHelper.verifyPin(pin, stored) ? settings : null;
    }

    // Backwards-compatible migratie: oude installaties sloegen de PIN in
    // platte tekst op. Bij een juiste login wordt direct gemigreerd naar PBKDF2.
    if (SecurityHelper.constantTimeEquals(pin, stored)) {
      final upgraded = Map<String, dynamic>.from(settings);
      upgraded['password_hash'] = SecurityHelper.createPinHash(pin);
      await _settings.put('user', upgraded);
      return upgraded;
    }
    return null;
  }

  // ===================
  // MEDICATION CONFIG
  // ===================
  
  @override
  Future<String> exportDatabaseToJson() async {
    String appVersion = '1.5.0';
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isNotEmpty) {
        appVersion = info.buildNumber.isNotEmpty
            ? '${info.version}+${info.buildNumber}'
            : info.version;
      }
    } catch (e) {
      AppLogger.debug('PackageInfo niet beschikbaar voor JSON-export: $e');
    }
    final Map<String, dynamic> result = {
      'export_date': DateTime.now().toIso8601String(),
      'app_version': appVersion,
      'tables': <String, dynamic>{},
    };
    
    (result['tables'] as Map<String, dynamic>)['settings'] = _settings.toMap().values
        .whereType<Map>()
        .map((e) {
      final map = SecurityHelper.stripSensitiveSettings(
        Map<String, dynamic>.from(e),
      );
      // Convert all values to strings for consistent export
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        cleanMap[key] = value?.toString() ?? value;
      });
      return cleanMap;
    }).toList();
    (result['tables'] as Map<String, dynamic>)['daily_logs'] = _dailyLogs.toMap().values.map((e) {
      final map = Map<String, dynamic>.from(e);
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        cleanMap[key] = value?.toString() ?? value;
      });
      return cleanMap;
    }).toList();
    (result['tables'] as Map<String, dynamic>)['srm_activities'] = _srmActivities.toMap().values.map((e) {
      final map = Map<String, dynamic>.from(e);
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        cleanMap[key] = value?.toString() ?? value;
      });
      return cleanMap;
    }).toList();
    (result['tables'] as Map<String, dynamic>)['medication_config'] = _medicationConfig.toMap().values.map((e) {
      final map = Map<String, dynamic>.from(e);
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        cleanMap[key] = value?.toString() ?? value;
      });
      return cleanMap;
    }).toList();
    (result['tables'] as Map<String, dynamic>)['medication_intake'] = _medicationIntake.toMap().values.map((e) {
      final map = Map<String, dynamic>.from(e);
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        cleanMap[key] = value?.toString() ?? value;
      });
      return cleanMap;
    }).toList();
    (result['tables'] as Map<String, dynamic>)['life_events'] = _lifeEvents.toMap().values.map((e) {
      final map = Map<String, dynamic>.from(e);
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        cleanMap[key] = value?.toString() ?? value;
      });
      return cleanMap;
    }).toList();
    (result['tables'] as Map<String, dynamic>)['crisis_plan'] = _crisisPlan.toMap().values.map((e) {
      final map = Map<String, dynamic>.from(e);
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        cleanMap[key] = value?.toString() ?? value;
      });
      return cleanMap;
    }).toList();
    (result['tables'] as Map<String, dynamic>)['prodromal_checklist'] = _prodromalChecklist.toMap().values.map((e) {
      final map = Map<String, dynamic>.from(e);
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        cleanMap[key] = value?.toString() ?? value;
      });
      return cleanMap;
    }).toList();
    (result['tables'] as Map<String, dynamic>)['prodromal_logs'] = _prodromalLogs.toMap().values.map((e) {
      final map = Map<String, dynamic>.from(e);
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        cleanMap[key] = value?.toString() ?? value;
      });
      return cleanMap;
    }).toList();
    (result['tables'] as Map<String, dynamic>)['episode_logs'] = _episodeLogs.toMap().values.map((e) {
      final map = Map<String, dynamic>.from(e);
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        cleanMap[key] = value?.toString() ?? value;
      });
      return cleanMap;
    }).toList();
    (result['tables'] as Map<String, dynamic>)['mood_assessment'] = _moodAssessment.toMap().values.map((e) {
      final map = Map<String, dynamic>.from(e);
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        cleanMap[key] = value?.toString() ?? value;
      });
      return cleanMap;
    }).toList();
    (result['tables'] as Map<String, dynamic>)['dagboek'] = _dagboekBox.toMap().values.map((e) {
      final map = Map<String, dynamic>.from(e);
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        cleanMap[key] = value?.toString() ?? value;
      });
      return cleanMap;
    }).toList();
    
    return jsonEncode(result);
  }

  @override
  Future<void> importDatabaseFromJson(String jsonString) async {
    final data = jsonDecode(jsonString) as Map<String, dynamic>;
    final tables = data['tables'] as Map<String, dynamic>;
    
    await clearAllData();
    
    if (tables['settings'] != null) {
      for (var row in tables['settings'] as List) {
        final map = Map<String, dynamic>.from(row);
        if (!map.containsKey('id')) {
          map['id'] = 'user';
        }
        // Ensure all values are strings for Hive compatibility
        final cleanMap = <String, dynamic>{};
        map.forEach((key, value) {
          cleanMap[key] = value?.toString() ?? value;
        });
        await _settings.put(map['id'], cleanMap);
      }
    }
    if (tables['daily_logs'] != null) {
      for (var row in tables['daily_logs'] as List) {
        final map = Map<String, dynamic>.from(row);
        if (!map.containsKey('id')) {
          map['id'] = map['date'] ?? DateTime.now().millisecondsSinceEpoch;
        }
        // Ensure all values are strings for Hive compatibility
        final cleanMap = <String, dynamic>{};
        map.forEach((key, value) {
          cleanMap[key] = value?.toString() ?? value;
        });
        // Wakker-gelegen afkappen op 4 uur (240 min) bij import — oude
        // backups kunnen invoer boven de limiet bevatten.
        final wakkerRaw = cleanMap['awake_minutes'];
        if (wakkerRaw != null) {
          final wakker = int.tryParse(wakkerRaw.toString());
          if (wakker != null && wakker > 240) {
            cleanMap['awake_minutes'] = '240';
          }
        }
        await _dailyLogs.put(map['id'], cleanMap);
      }
    }
    if (tables['srm_activities'] != null) {
      for (var row in tables['srm_activities'] as List) {
        final map = Map<String, dynamic>.from(row);
        if (!map.containsKey('id')) {
          map['id'] = DateTime.now().millisecondsSinceEpoch;
        }
        // Ensure all values are strings for Hive compatibility
        final cleanMap = <String, dynamic>{};
        map.forEach((key, value) {
          cleanMap[key] = value?.toString() ?? value;
        });
        await _srmActivities.put(map['id'], cleanMap);
      }
    }
    if (tables['medication_config'] != null) {
      for (var row in tables['medication_config'] as List) {
        final map = Map<String, dynamic>.from(row);
        if (!map.containsKey('id')) {
          map['id'] = DateTime.now().millisecondsSinceEpoch;
        }
        // Ensure all values are strings for Hive compatibility
        final cleanMap = <String, dynamic>{};
        map.forEach((key, value) {
          cleanMap[key] = value?.toString() ?? value;
        });
        await _medicationConfig.put(map['id'], cleanMap);
      }
    }
    if (tables['medication_intake'] != null) {
      for (var row in tables['medication_intake'] as List) {
        final map = Map<String, dynamic>.from(row);
        if (!map.containsKey('id')) {
          map['id'] = DateTime.now().millisecondsSinceEpoch;
        }
        // Ensure all values are strings for Hive compatibility
        final cleanMap = <String, dynamic>{};
        map.forEach((key, value) {
          cleanMap[key] = value?.toString() ?? value;
        });
        await _medicationIntake.put(map['id'], cleanMap);
      }
    }
    if (tables['life_events'] != null) {
      for (var row in tables['life_events'] as List) {
        final map = Map<String, dynamic>.from(row);
        if (!map.containsKey('id')) {
          map['id'] = DateTime.now().millisecondsSinceEpoch;
        }
        // Ensure all values are strings for Hive compatibility
        final cleanMap = <String, dynamic>{};
        map.forEach((key, value) {
          cleanMap[key] = value?.toString() ?? value;
        });
        await _lifeEvents.put(map['id'], cleanMap);
      }
    }
    if (tables['crisis_plan'] != null) {
      for (var row in tables['crisis_plan'] as List) {
        final map = Map<String, dynamic>.from(row);
        if (!map.containsKey('id')) {
          map['id'] = _nieuweSleutel(_crisisPlan);
        }
        // Ensure all values are strings for Hive compatibility
        final cleanMap = <String, dynamic>{};
        map.forEach((key, value) {
          cleanMap[key] = value?.toString() ?? value;
        });
        await _crisisPlan.put(map['id'], cleanMap);
      }
    }
    if (tables['prodromal_checklist'] != null) {
      for (var row in tables['prodromal_checklist'] as List) {
        final map = Map<String, dynamic>.from(row);
        if (!map.containsKey('id')) {
          map['id'] = _nieuweSleutel(_prodromalChecklist);
        }
        // Ensure all values are strings for Hive compatibility
        final cleanMap = <String, dynamic>{};
        map.forEach((key, value) {
          cleanMap[key] = value?.toString() ?? value;
        });
        await _prodromalChecklist.put(map['id'], cleanMap);
      }
    }
    if (tables['prodromal_logs'] != null) {
      for (var row in tables['prodromal_logs'] as List) {
        final map = Map<String, dynamic>.from(row);
        if (!map.containsKey('id')) {
          map['id'] = _nieuweSleutel(_prodromalLogs);
        }
        // Ensure all values are strings for Hive compatibility
        final cleanMap = <String, dynamic>{};
        map.forEach((key, value) {
          cleanMap[key] = value?.toString() ?? value;
        });
        await _prodromalLogs.put(map['id'], cleanMap);
      }
    }
    if (tables['episode_logs'] != null) {
      for (var row in tables['episode_logs'] as List) {
        final map = Map<String, dynamic>.from(row);
        if (!map.containsKey('id')) {
          map['id'] = _nieuweSleutel(_episodeLogs);
        }
        final cleanMap = <String, dynamic>{};
        map.forEach((key, value) {
          cleanMap[key] = value?.toString() ?? value;
        });
        await _episodeLogs.put(map['id'], cleanMap);
      }
    }
    if (tables['mood_assessment'] != null) {
      for (var row in tables['mood_assessment'] as List) {
        final map = Map<String, dynamic>.from(row);
        if (!map.containsKey('id')) {
          map['id'] = map['date'] ?? _nieuweSleutel(_moodAssessment);
        }
        final cleanMap = <String, dynamic>{};
        map.forEach((key, value) {
          cleanMap[key] = value?.toString() ?? value;
        });
        await _moodAssessment.put(map['id'], cleanMap);
      }
    }
    if (tables['dagboek'] != null) {
      for (var row in tables['dagboek'] as List) {
        final map = Map<String, dynamic>.from(row);
        if (!map.containsKey('id')) {
          map['id'] = map['date'] ?? _nieuweSleutel(_dagboekBox);
        }
        final cleanMap = <String, dynamic>{};
        map.forEach((key, value) {
          cleanMap[key] = value?.toString() ?? value;
        });
        await _dagboekBox.put(map['id'], cleanMap);
      }
    }
  }

  @override
  Future<void> clearAllData() async {
    for (final naam in _alleBoxes) {
      if (Hive.isBoxOpen(naam)) {
        await Hive.box(naam).clear();
      }
    }
  }
}
