import 'dart:convert';
import '../utils/notif_strings.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../database/database_repository.dart';
import '../service_locator.dart' show db;
import 'backup_map_service.dart';
import '../utils/backup_crypto.dart';
import '../utils/logger.dart';
import '../utils/security_helper.dart';

class BackupService {
  // Via de locator, nooit rechtstreeks naar een losse database-implementatie:
  // op Android is Hive leidend (09-2026: SQLite-schrijfacties waren onzichtbaar
  // voor de UI; de SQLite-tak is daarom inmiddels verwijderd). Getter i.p.v.
  // static final: db bestaat pas na initDatabase().
  static DatabaseRepository get _db => db;

  /// Export all data - SQLite AND Hive
  static Future<Map<String, dynamic>> exportAllData() async {
    final export = <String, dynamic>{
      'schema_version': '2',
      'export_date': DateTime.now().toIso8601String(),
      'app_version': '1.0.0',
      'data': {},
    };

    // Export SQLite tables
    try {
      final dailyLogs = await _db.getDailyLogs();
      if (dailyLogs.isNotEmpty) {
        export['data']['sqlite_daily_logs'] = dailyLogs;
        debugPrint('BackupService: exported ${dailyLogs.length} daily logs from SQLite');
      }
    } catch (e) {
      debugPrint('BackupService: error exporting SQLite daily_logs - $e');
    }

    try {
      final srmActivities = await _db.getSrmActivities('');
      if (srmActivities.isNotEmpty) {
        export['data']['sqlite_srm_activities'] = srmActivities;
        debugPrint('BackupService: exported ${srmActivities.length} SRM activities from SQLite');
      }
    } catch (e) {
      debugPrint('BackupService: error exporting SQLite SRM activities - $e');
    }

    // Export SQLite settings (username, sleep times, etc.) — zonder PIN/lockout
    try {
      final settings = await _db.getSettings();
      if (settings != null && settings.isNotEmpty) {
        final safeSettings = SecurityHelper.stripSensitiveSettings(settings);
        export['data']['sqlite_settings'] = safeSettings;
        debugPrint('BackupService: exported settings from SQLite');
      }
    } catch (e) {
      debugPrint('BackupService: error exporting SQLite settings - $e');
    }

    // Export SQLite medication tables
    try {
      final medConfigs = await _db.getMedicationConfigsAll();
      if (medConfigs.isNotEmpty) {
        export['data']['sqlite_medication_config'] = medConfigs;
        debugPrint('BackupService: exported ${medConfigs.length} medication configs from SQLite');
      }
    } catch (e) {
      debugPrint('BackupService: error exporting SQLite medication_config - $e');
    }
    try {
      final medSchedules = await _db.getMedicationSchedules();
      if (medSchedules.isNotEmpty) {
        export['data']['sqlite_medication_schedule'] = medSchedules;
        debugPrint('BackupService: exported ${medSchedules.length} medication schedules from SQLite');
      }
    } catch (e) {
      debugPrint('BackupService: error exporting SQLite medication_schedule - $e');
    }
    try {
      final medIntakes = await _db.getMedicationIntakeRange('2000-01-01', '2099-12-31');
      if (medIntakes.isNotEmpty) {
        export['data']['sqlite_medication_intake'] = medIntakes;
        debugPrint('BackupService: exported ${medIntakes.length} medication intakes from SQLite');
      }
    } catch (e) {
      debugPrint('BackupService: error exporting SQLite medication_intake - $e');
    }

    // Export alle Hive-boxes (moet overeenkomen met HiveDatabaseHelper._alleBoxes)
    final boxNames = [
      'settings',
      'daily_logs',
      'srm_activities',
      'medication_config',
      'medication_intake',
      'medication_schedule',
      'life_events',
      'weight_logs',
      'medical_appointments',
      'crisis_plan',
      'prodromal_checklist',
      'prodromal_logs',
      'episode_logs',
      'mood_assessment',
      'daily_dagboek',
    ];

    for (final boxName in boxNames) {
      try {
        if (!Hive.isBoxOpen(boxName)) {
          debugPrint('BackupService: box $boxName not open, skipping');
          continue;
        }
        final box = Hive.box(boxName);
        final boxData = <String, dynamic>{};
        for (final key in box.keys) {
          final value = box.get(key);
          if (value != null) {
            if (boxName == 'settings' && value is Map) {
              boxData[key.toString()] = SecurityHelper.stripSensitiveSettings(
                Map<String, dynamic>.from(value),
              );
            } else {
              boxData[key.toString()] = value;
            }
          }
        }
        if (boxData.isNotEmpty) {
          export['data'][boxName] = boxData;
          debugPrint('BackupService: exported ${boxData.length} items from Hive box $boxName');
        }
      } catch (e) {
        debugPrint('BackupService: skipping box $boxName - $e');
      }
    }

    return export;
  }

  /// Codeert een backup-map naar bytes: standaard gzip-gecomprimeerde JSON,
  /// of (wanneer [password] niet leeg is) een AES-256-CBC + HMAC-SHA256
  /// versleutelde JSON-envelop rondom die gecomprimeerde JSON.
  static Uint8List encodeBackupBytes(
    Map<String, dynamic> data, {
    String? password,
  }) {
    final jsonString = jsonEncode(data);
    final zipped = Uint8List.fromList(GZipCodec().encode(utf8.encode(jsonString)));
    if (password != null && password.isNotEmpty) {
      final envelope = BackupCrypto.encrypt(zipped, password);
      return Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
    }
    return zipped;
  }

  /// Save backup to Downloads folder (direct, no share sheet)
  ///
  /// Bij [auto] bepaalt de gekozen FREQUENTIE de bestandsnaam: 'dagelijks' en
  /// '3dagen' krijgen een datumnaam (`ritme_backup_auto_2026-09-25.json`),
  /// 'week' een weeknaam (`ritme_backup_auto_2026-W39.json`).
  ///
  /// Waarom dat onderscheid: eerder was de naam ALTIJD per ISO-week, ongeacht
  /// de frequentie. Koos je 'dagelijks', dan schreef elke dag naar hetzelfde
  /// weekbestand en overschreef de vorige — je zag één bestand per week en de
  /// geschiedenis van maandag was weg zodra dinsdag draaide.
  static Future<String> saveLocalBackup({bool auto = false, String? freq, String? password}) async {
    final data = await exportAllData();
    final payload = encodeBackupBytes(data, password: password);

    final gekozenFreq = freq ?? await huidigeFrequentie();
    final bestandsnaam = auto
        ? autoBackupBestandsnaam(DateTime.now(), freq: gekozenFreq)
        : "ritme_backup_${DateTime.now().toIso8601String().replaceAll(':', '-').split('.')[0]}.json";

    // Schrijven naar Downloads lukt op moderne Android (scoped storage,
    // targetSdk 36) niet via een raw path — writeAsString gooit dan. Volgorde:
    // 1. gekozen SAF-map (overleeft de-installatie), 2. Downloads proberen,
    // 3. app-map (altijd schrijfbaar, maar weg bij verwijderen). Zonder deze
    // terugval faalde de automatische backup bij ELKE opstart stil (09-2026).
    // Eerst de SAF-map: die schrijft via ContentResolver, niet via File.
    if (await BackupMapService.schrijf(
        bestandsnaam, payload)) {
      if (auto) {
        await BackupMapService.ruimOp(behoud: autoBackupBehoudVoor(gekozenFreq));
      }
      await markeerBackupGemaakt();
      // Pad voor in de melding: mapnaam + bestand (geen raw path bij SAF).
      final mapnaam = await BackupMapService.mapNaam();
      return '${mapnaam ?? 'backupmap'}:$bestandsnaam';
    }

    final pogingen = <Directory>[];
    try {
      if (Platform.isAndroid) {
        final downloads = Directory('/storage/emulated/0/Download');
        if (downloads.existsSync()) {
          pogingen.add(downloads);
        } else {
          final sdcard = Directory('/sdcard/Download');
          if (sdcard.existsSync()) pogingen.add(sdcard);
        }
      }
    } catch (e) {
      debugPrint('BackupService: Downloads niet bereikbaar, terugval - $e');
    }
    pogingen.add(await getApplicationDocumentsDirectory());

    File? gelukt;
    Object? laatsteFout;
    for (final dir in pogingen) {
      try {
        final file = File('${dir.path}/$bestandsnaam');
        await file.writeAsBytes(payload, flush: true);
        gelukt = file;
        break;
      } catch (e) {
        laatsteFout = e;
      }
    }
    if (gelukt == null) {
      throw Exception('Backup schrijven mislukt (ook terugval): $laatsteFout');
    }
    final file = gelukt;
    await markeerBackupGemaakt();

    // Alleen bij auto: maximaal [behoud] automatische weekbestanden bewaren.
    // Handmatige backups blijven altijd staan. Opruimen gebeurt in BEIDE
    // mappen (oude weken kunnen nog in Downloads staan van vóór de terugval).
    if (auto) {
      for (final dir in pogingen) {
        await ruimOudeAutoBackupsOp(dir,
            behoud: autoBackupBehoudVoor(gekozenFreq));
      }
    }

    return file.path;
  }

  /// Share backup via email or other apps
  static Future<void> shareBackup({String? password}) async {
    final data = await exportAllData();
    await markeerBackupGemaakt();
    final payload = encodeBackupBytes(data, password: password);
    debugPrint('BackupService: share payload bytes ${payload.length}');
    String filePath;
    try {
      final dir = await getExternalStorageDirectory();
      if (dir != null) {
        final downloadsPath = dir.path.replaceAll('/Android/data/com.danield.ritme/files', '/Download');
        final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-').split('.')[0];
        final file = File('$downloadsPath/ritme_backup_$timestamp.json');
        await file.writeAsBytes(payload, flush: true);
        filePath = file.path;
      } else {
        throw Exception('No external storage');
      }
    } catch (e) {
      // Fallback
      final dir = await getApplicationDocumentsDirectory();
      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final file = File('${dir.path}/ritme_backup_$timestamp.json');
      await file.writeAsBytes(payload, flush: true);
      filePath = file.path;
    }
    
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(filePath)],
        subject: 'Ritme Backup ${DateTime.now().toString().split(' ')[0]}',
        text: NotifStrings.backupText,
      ),
    );
  }

  /// Restore data from JSON map.
  ///
  /// Geeft de lijst terug van secties die NIET konden worden hersteld
  /// (bv. 'medication_intake'). Een lege lijst betekent: alles gelukt.
  /// Er wordt zoveel mogelijk geprobeerd, maar een sectie die stuk is, zegt
  /// dat ook — in plaats van hem stil over te slaan.
  static Future<List<String>> restoreFromData(Map<String, dynamic> data) async {
    final failures = <String>[];
    final raw = data['data'];
    if (raw is! Map) throw Exception('Invalid backup format');
    final boxesData = Map<String, dynamic>.from(raw);

    // Snapshot lokale PIN- en biometrie-instellingen vóórdat sqlite_settings
    // of Hive settings worden overschreven.
    Map<String, dynamic>? preservedLocalAuth;
    if (Hive.isBoxOpen('settings')) {
      final rawLocal = Hive.box('settings').get('user');
      if (rawLocal is Map) {
        preservedLocalAuth = <String, dynamic>{};
        for (final key in SecurityHelper.sensitiveSettingsKeys) {
          if (rawLocal[key] != null) {
            preservedLocalAuth[key] = rawLocal[key];
          }
        }
        if (rawLocal['biometric_enabled'] != null) {
          preservedLocalAuth['biometric_enabled'] = rawLocal['biometric_enabled'];
        }
      }
    }

    // Restore SQLite settings first (username, sleep times, etc.) — zonder PIN/lockout
    if (boxesData.containsKey('sqlite_settings')) {
      try {
        final settingsData = SecurityHelper.stripSensitiveSettings(
          Map<String, dynamic>.from(boxesData['sqlite_settings'] as Map),
        );
        if (preservedLocalAuth != null) {
          for (final entry in preservedLocalAuth.entries) {
            if (entry.key != 'biometric_enabled' ||
                !settingsData.containsKey('biometric_enabled')) {
              settingsData[entry.key] = entry.value;
            }
          }
        }
        await _db.updateSettingsMap(settingsData);
        debugPrint('BackupService: restored SQLite settings');
      } catch (e) {
        debugPrint('BackupService: error restoring SQLite settings - $e');
        failures.add('settings');
      }
    }

    // Restore SQLite tables
    if (boxesData.containsKey('sqlite_daily_logs')) {
      try {
        final logs = boxesData['sqlite_daily_logs'] as List<dynamic>;
        for (final log in logs) {
          await _db.upsertDailyLog(log as Map<String, dynamic>);
        }
        debugPrint('BackupService: restored ${logs.length} daily logs');
      } catch (e) {
        debugPrint('BackupService: error restoring daily logs - $e');
        failures.add('daily_logs');
      }
    }

    if (boxesData.containsKey('sqlite_srm_activities')) {
      try {
        final activities = boxesData['sqlite_srm_activities'] as List<dynamic>;
        for (final activity in activities) {
          await _db.insertSrmActivityMap(activity as Map<String, dynamic>);
        }
        debugPrint('BackupService: restored ${activities.length} SRM activities');
      } catch (e) {
        debugPrint('BackupService: error restoring SRM activities - $e');
        failures.add('srm_activities');
      }
    }

    // Restore SQLite medication tables
    if (boxesData.containsKey('sqlite_medication_config')) {
      try {
        final configs = boxesData['sqlite_medication_config'] as List<dynamic>;
        for (final config in configs) {
          final map = config as Map<String, dynamic>;
          // UPSERT OP ORIGINELE ID, niet opnieuw genereren.
          //
          // De vorige versie gebruikte insertMedicationConfig(), wat altijd
          // een NIEUWE id genereert en de originele id negeert. Maar intake-
          // rijen verwijzen naar die originele id — en direct daarna worden de
          // Hive-boxes met de originele data overschreven. Resultaat: de
          // geïmporteerde config bleef als DUBBEL naast de Hive-origineel
          // staan (twee keer "Lurasidon" in het scherm), en dosisupdates via
          // Keuze A gingen alleen naar de ene helft.
          final rawId = map['id'];
          final id = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
          final zoNodig = map['zo_nodig'] == 1 || map['zo_nodig'] == '1' || map['zo_nodig'] == true;
          if (id != null) {
            await _db.upsertMedicationConfigById(
              id,
              map['naam']?.toString() ?? '',
              map['dosering']?.toString(),
              map['eenheid']?.toString(),
              reminderEnabled: map['reminder_enabled'] != 0 && map['reminder_enabled'] != '0',
              zoNodig: zoNodig,
            );
          } else {
            // Geen bruikbare id in de backup: vallen terug op de oude weg.
            await _db.insertMedicationConfig(
              map['naam']?.toString() ?? '',
              map['dosering']?.toString(),
              map['eenheid']?.toString(),
              reminderEnabled: map['reminder_enabled'] != 0 && map['reminder_enabled'] != '0',
              zoNodig: zoNodig,
            );
          }
        }
        debugPrint('BackupService: restored ${configs.length} medication configs');
      } catch (e) {
        debugPrint('BackupService: error restoring medication configs - $e');
        failures.add('medication_config');
      }
    }
    if (boxesData.containsKey('sqlite_medication_schedule')) {
      try {
        final schedules = boxesData['sqlite_medication_schedule'] as List<dynamic>;
        for (final sched in schedules) {
          final map = sched as Map<String, dynamic>;
          final rawId = map['medication_id'];
          final medId = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
          if (medId == null) continue;
          await _db.insertMedicationSchedule(
            medId,
            map['reminder_time']?.toString() ?? '',
            map['days_of_week']?.toString() ?? '',
          );
        }
        debugPrint('BackupService: restored ${schedules.length} medication schedules');
      } catch (e) {
        debugPrint('BackupService: error restoring medication schedules - $e');
        failures.add('medication_schedule');
      }
    }
    if (boxesData.containsKey('sqlite_medication_intake')) {
      try {
        final intakes = boxesData['sqlite_medication_intake'] as List<dynamic>;
        for (final intake in intakes) {
          final map = intake as Map<String, dynamic>;
          await _db.insertMedicationIntakeMap(map);
        }
        debugPrint('BackupService: restored ${intakes.length} medication intakes');
      } catch (e) {
        debugPrint('BackupService: error restoring medication intakes - $e');
        failures.add('medication_intake');
      }
    }

    // Restore Hive boxes
    for (final entry in boxesData.entries) {
      final boxName = entry.key;
      // Skip SQLite entries already handled above
      if (boxName.startsWith('sqlite_')) continue;
      
      final boxData = entry.value as Map<String, dynamic>;
      
      try {
        // Check if box is open, skip if not
        if (!Hive.isBoxOpen(boxName)) {
          debugPrint('BackupService: box $boxName not open, skipping');
          failures.add(boxName);
          continue;
        }
        // Eerst álle entries valideren vóórdat er ook maar iets gewist wordt.
        // Bij een ongeldige entry blijft de oude data volledig intact.
        final staged = <dynamic, dynamic>{};
        for (final item in boxData.entries) {
          final value = item.value;
          final intKey = int.tryParse(item.key);
          final restoredKey = (intKey != null &&
                  intKey >= 0 &&
                  intKey <= 0xFFFFFFFF &&
                  intKey.toString() == item.key)
              ? intKey
              : item.key;

          if (boxName == 'settings' && value is! Map) {
            // In settings staan ook primitieve vlaggen zoals onboarding_done
            // en migratie-markers; die mogen blijven bestaan.
            staged[restoredKey] = value;
            continue;
          }
          if (value is! Map) {
            throw FormatException('rij geen map in $boxName: ${value.runtimeType}');
          }
          final mapValue = Map<String, dynamic>.from(value);
          staged[restoredKey] = boxName == 'settings'
              ? SecurityHelper.stripSensitiveSettings(mapValue)
              : mapValue;
        }
        final box = Hive.box(boxName);
        if (boxName == 'settings' &&
            preservedLocalAuth != null &&
            preservedLocalAuth.isNotEmpty) {
          // Behoud de lokale PIN-hash en biometrie-vlag van dit toestel zodat
          // een backup-restore nooit de huidige vergrendeling wist of een
          // oude platte-tekst PIN uit een oudere backup terugzet.
          final restoredUser = staged['user'] is Map
              ? Map<String, dynamic>.from(staged['user'] as Map)
              : <String, dynamic>{'id': 'user', 'username': 'user'};
          for (final entry in preservedLocalAuth.entries) {
            if (entry.key != 'biometric_enabled' ||
                !restoredUser.containsKey('biometric_enabled')) {
              restoredUser[entry.key] = entry.value;
            }
          }
          staged['user'] = restoredUser;
        }
        await box.clear();
        await box.putAll(staged);
        debugPrint('BackupService: restored box $boxName');
      } catch (e) {
        debugPrint('BackupService: error restoring box $boxName - $e');
        failures.add(boxName);
      }
    }

    return failures;
  }

  /// Restore from local file
  static Future<List<String>> restoreFromFile(
    String filePath, {
    String? password,
  }) async {
    final data = await _readBackupJson(filePath, password: password);
    return restoreFromData(data);
  }

  /// Controleert of een backupbestand met een wachtwoord is versleuteld.
  static Future<bool> isBackupFileEncrypted(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return false;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return false;
      final jsonString =
          (bytes.length >= 2 && bytes[0] == 0x1f && bytes[1] == 0x8b)
              ? utf8.decode(GZipCodec().decode(bytes))
              : utf8.decode(bytes);
      final decoded = jsonDecode(jsonString);
      return BackupCrypto.isEncryptedEnvelope(decoded);
    } catch (e) {
      AppLogger.warning('Encryptiecheck op backupbestand mislukt', error: e);
      return false;
    }
  }

  static String _decodeMaybeGzipBytes(List<int> bytes) {
    return (bytes.length >= 2 && bytes[0] == 0x1f && bytes[1] == 0x8b)
        ? utf8.decode(GZipCodec().decode(bytes))
        : utf8.decode(bytes);
  }

  /// Leest een backupbestand, ontsleutelt/decomprimeert indien nodig en
  /// valideert de structuur. Geeft de JSON-map terug, of gooit een duidelijke
  /// fout (waaronder [BackupPasswordRequiredException] of
  /// [BackupWrongPasswordException]) die de UI netjes kan tonen.
  static Future<Map<String, dynamic>> _readBackupJson(
    String filePath, {
    String? password,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) throw Exception('File not found');

    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) throw Exception('Leeg bestand');

    final String jsonString;
    try {
      jsonString = _decodeMaybeGzipBytes(bytes);
    } catch (_) {
      throw Exception('Bestand kon niet worden gelezen');
    }

    Object? decoded;
    try {
      decoded = jsonDecode(jsonString);
    } catch (_) {
      throw Exception('Geen geldige JSON');
    }

    if (BackupCrypto.isEncryptedEnvelope(decoded)) {
      final envelope = Map<String, dynamic>.from(decoded as Map);
      if (password == null || password.isEmpty) {
        throw const BackupPasswordRequiredException();
      }
      final decryptedBytes = BackupCrypto.decrypt(envelope, password);
      final String innerJson;
      try {
        innerJson = _decodeMaybeGzipBytes(decryptedBytes);
      } catch (_) {
        throw Exception('Bestand kon niet worden gelezen');
      }
      try {
        decoded = jsonDecode(innerJson);
      } catch (_) {
        throw Exception('Geen geldige JSON');
      }
    }

    if (decoded is! Map<String, dynamic>) {
      throw Exception('Geen geldig Ritme-backupbestand');
    }

    final version = (decoded['schema_version'] ?? '1').toString();
    if (int.tryParse(version) == null || int.parse(version) < 1) {
      throw Exception('Ongeldige schema-versie: $version');
    }

    return decoded;
  }

  /// Telt de elementen van een lijst of map (0 als onbekend type).
  static int _tel(Object? v) {
    if (v is List) return v.length;
    if (v is Map) return v.length;
    return 0;
  }

  /// Leest en valideert een backupbestand en geeft een samenvatting terug
  /// zónder iets te herstellen. Zo kan de UI eerst laten zien wat er in het
  /// bestand zit (preview) vóór het daadwerkelijke herstel.
  static Future<Map<String, dynamic>> inspectBackupFile(
    String filePath, {
    String? password,
  }) async {
    final data = await _readBackupJson(filePath, password: password);
    final raw = data['data'];
    final d = (raw is Map<String, dynamic>) ? raw : const <String, dynamic>{};
    return <String, dynamic>{
      'export_date': data['export_date']?.toString(),
      'app_version': data['app_version']?.toString(),
      'schema_version': int.tryParse((data['schema_version'] ?? '1').toString()) ?? 1,
      'daily_logs': _tel(d['sqlite_daily_logs']) + _tel(d['daily_logs']),
      'appointments': _tel(d['medical_appointments']),
      'srm_activities': _tel(d['sqlite_srm_activities']) + _tel(d['srm_activities']),
      'medication_config': _tel(d['sqlite_medication_config']) + _tel(d['medication_config']),
      'medication_schedule': _tel(d['sqlite_medication_schedule']) + _tel(d['medication_schedule']),
      'medication_intake': _tel(d['sqlite_medication_intake']) + _tel(d['medication_intake']),
      'dagboek': _tel(d['daily_dagboek']),
      'weight_logs': _tel(d['weight_logs']),
      'life_events': _tel(d['life_events']),
      'crisis_plan': _tel(d['crisis_plan']),
      'prodromal_checklist': _tel(d['prodromal_checklist']),
      'prodromal_logs': _tel(d['prodromal_logs']),
      'episode_logs': _tel(d['episode_logs']),
      'mood_assessment': _tel(d['mood_assessment']),
    };
  }

  // ===================
  // AUTOMATISCHE BACKUP
  // ===================

  /// Instelling-sleutels (vrije settings-map, zie HiveDatabaseHelper).
  static const autoBackupFreqKey = 'auto_backup_freq';
  static const lastAutoBackupKey = 'last_auto_backup';

  /// Tijdstip van de laatst voltooide backup (handmatig of automatisch).
  /// Wordt gebruikt voor de backup-herinnering.
  static const lastBackupAtKey = 'last_backup_at';

  /// Markeer dat er zojuist een backup gemaakt is (voor de backup-herinnering).
  static Future<void> markeerBackupGemaakt() async {
    try {
      final settings = await _db.getSettings() ?? <String, dynamic>{};
      final merged = Map<String, dynamic>.from(settings);
      merged[lastBackupAtKey] = DateTime.now().toIso8601String();
      await _db.updateSettingsMap(merged);
    } catch (e, stackTrace) {
      AppLogger.error('Backup-tijd markeren mislukt', error: e, stackTrace: stackTrace);
    }
  }

  /// Toegestane frequenties. Standaard wekelijks: bij een verse installatie
  /// wordt er dan in ieder geval een backup gemaakt.
  static const freqStandaard = freqWeek;
  static const freqUit = 'uit';
  static const freqDagelijks = 'dagelijks';
  static const freq3Dagen = '3dagen';
  static const freqWeek = 'week';

  /// Aantal automatische weekbestanden dat bewaard blijft (oudste weken
  /// worden opgeruimd). Eén bestand per week, dus dit zijn weken.
  static const autoBackupBehoud = 4;

  /// Pure interval-logica, zonder DB — daarom direct unit-testbaar.
  ///
  /// Geeft true als er nog nooit een automatische backup was ([lastIso] null
  /// of onleesbaar) en de frequentie niet 'uit' staat, of als het interval
  /// sinds de laatste verstreken is.
  static bool autoBackupVerschuldigd(String freq, String? lastIso, DateTime now) {
    final interval = switch (freq) {
      freqDagelijks => const Duration(days: 1),
      freq3Dagen => const Duration(days: 3),
      freqWeek => const Duration(days: 7),
      _ => null,
    };
    if (interval == null) return false;
    if (lastIso == null || lastIso.isEmpty) return true;
    final last = DateTime.tryParse(lastIso);
    if (last == null) return true;
    return now.difference(last) >= interval;
  }

  /// Draait bij het opstarten (zie main): maakt een automatische backup als
  /// het interval verstreken is. Met [force] = true wordt het interval
  /// overgeslagen (voor de testknop in Instellingen), behalve als de
  /// frequentie op 'uit' staat. Geeft true terug als er een backup gemaakt
  /// is. Gooit nooit — een mislukte backup mag de opstart niet breken.
  static Future<bool> maybeAutoBackup({DateTime? now, bool force = false}) async {
    try {
      final settings = await _db.getSettings();
      final freq = settings?[autoBackupFreqKey]?.toString() ?? freqStandaard;
      final last = settings?[lastAutoBackupKey]?.toString();
      final effectiefNu = now ?? DateTime.now();
      if (force) {
        if (freq == freqUit) return false;
      } else if (!autoBackupVerschuldigd(freq, last, effectiefNu)) {
        return false;
      }
      await saveLocalBackup(auto: true, freq: freq);
      final merged = Map<String, dynamic>.from(settings ?? {});
      merged[lastAutoBackupKey] = effectiefNu.toIso8601String();
      await _db.updateSettingsMap(merged);
      debugPrint('BackupService: automatische backup gemaakt (freq=$freq, force=$force)');
      return true;
    } catch (e, stackTrace) {
      // Nooit gooien (opstart!), maar wél loggen: stil falen kostte ons
      // weken ("nog nooit een backup") voordat iemand het zag.
      AppLogger.error('BackupService: automatische backup mislukt',
          error: e, stackTrace: stackTrace);
      return false;
    }
  }

  /// Bestandsnaam voor de automatische backup.
  ///
  /// De naam volgt de GEKOZEN FREQUENTIE, want anders overschrijft een
  /// dagelijkse backup zichzelf zeven keer per week:
  ///  - 'dagelijks' en '3dagen' → datumnaam, één bestand per dag
  ///    (`ritme_backup_auto_2026-09-25.json`). Twee runs op dezelfde dag
  ///    overschrijven elkaar, wat de bedoeling is.
  ///  - 'week' (en alles wat geen dagfrequentie is) → weeknaam, één bestand
  ///    per ISO-week (`ritme_backup_auto_2026-W39.json`), dat bij elke run in
  ///    die week overschreven wordt.
  ///
  /// Het jaar in de weeknaam is het ISO-weekjaar (de donderdag bepaalt):
  /// 29-12-2025 valt in week 1 van 2026 en heet dus `2026-W01`.
  static String autoBackupBestandsnaam(DateTime now, {String? freq}) {
    final effectief = freq ?? freqStandaard;
    if (effectief == freqDagelijks || effectief == freq3Dagen) {
      return 'ritme_backup_auto_'
          '${now.year}-${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')}.json';
    }
    final donderdag = now.add(Duration(days: 4 - now.weekday));
    final weekjaar = donderdag.year;
    final week = isoWeekNummer(now);
    return 'ritme_backup_auto_$weekjaar-W${week.toString().padLeft(2, '0')}.json';
  }

  /// Hoeveel automatische bestanden bewaard blijven, afhankelijk van de
  /// frequentie. Eén constante zou bij 'dagelijks' maar vier DAGEN geschiedenis
  /// geven; dit houdt de dekking vergelijkbaar (ongeveer een maand).
  static int autoBackupBehoudVoor(String freq) => switch (freq) {
        freqDagelijks => 14, // twee weken
        freq3Dagen => 10, // een maand
        _ => autoBackupBehoud, // 4 weken
      };

  /// Huidige frequentie uit de instellingen (valt terug op de standaard).
  static Future<String> huidigeFrequentie() async {
    try {
      final settings = await _db.getSettings();
      return settings?[autoBackupFreqKey]?.toString() ?? freqStandaard;
    } catch (_) {
      return freqStandaard;
    }
  }

  /// ISO-8601-weeknummer (1-53), zonder pakket nodig.
  ///
  /// Let op: gerekend in UTC-dagen. Met lokale middernachten sluipt de
  /// zomertijd-overgang erin (259 dagen − 1 uur → inDays = 258), waardoor
  /// het weeknummer van het tijdstip op de dag zou afhangen.
  static int isoWeekNummer(DateTime datum) {
    final donderdag = datum.add(Duration(days: 4 - datum.weekday));
    final d0 = DateTime.utc(donderdag.year, donderdag.month, donderdag.day);
    final j0 = DateTime.utc(donderdag.year, 1, 1);
    return (d0.difference(j0).inDays ~/ 7) + 1;
  }

  /// Ruimt oude automatische bestanden op tot [behoud] stuks (nieuwste
  /// blijven). Werkt voor zowel datum- als weeknamen: alles met
  /// `ritme_backup_auto_` wordt op wijzigingsdatum gesorteerd. Handmatige
  /// backups (`ritme_backup_*.json` zonder `_auto`) blijven altijd staan.
  static Future<void> ruimOudeAutoBackupsOp(Directory dir, {int behoud = autoBackupBehoud}) async {
    try {
      if (!await dir.exists()) return;
      final autos = await dir
          .list()
          .where((e) => e is File && e.path.contains('ritme_backup_auto_') && e.path.endsWith('.json'))
          .cast<File>()
          .toList();
      if (autos.length <= behoud) return;
      final stats = <File, DateTime>{};
      for (final f in autos) {
        stats[f] = (await f.stat()).modified;
      }
      autos.sort((a, b) => stats[a]!.compareTo(stats[b]!));
      for (final oud in autos.take(autos.length - behoud)) {
        await oud.delete();
      }
      debugPrint('BackupService: ${autos.length - behoud} oude auto-backups opgeruimd');
    } catch (e) {
      debugPrint('BackupService: opruimen auto-backups mislukt (niet-fataal) - $e');
    }
  }
}
