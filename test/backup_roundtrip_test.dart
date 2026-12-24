// Round-trip-test voor de backup: alles wat de app kan schrijven moet na een
// volledige export → wissen → restore identiek terugkomen. Dit dekt de
// klassieke restore-bugs (string-sleutels na restore, stille deelrestores).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:ritme/database/hive_database_helper.dart';
import 'package:ritme/service_locator.dart';
import 'package:ritme/services/backup_service.dart';

const _boxen = [
  'settings', 'daily_logs', 'srm_activities', 'mood_assessment',
  'medication_config', 'medication_intake', 'medication_schedule',
  'life_events', 'weight_logs', 'medical_appointments', 'crisis_plan',
  'prodromal_checklist', 'prodromal_logs', 'episode_logs', 'daily_dagboek',
];

void main() {
  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('ritme_roundtrip');
    Hive.init(dir.path);
    for (final naam in _boxen) {
      if (!Hive.isBoxOpen(naam)) await Hive.openBox(naam);
    }
    setDbForTesting(HiveDatabaseHelper.instance);
  });

  setUp(() async {
    for (final naam in _boxen) {
      await Hive.box(naam).clear();
    }
  });

  test('export -> wis -> restore brengt alles intact terug en faalt nergens', () async {
    final db = HiveDatabaseHelper.instance;

    // Seed: verspreiding over zo veel mogelijk secties.
    await db.updateSettingsMap({'username': 'Daan', 'target_slaap': '23:00'});
    await db.upsertDailyLog({'date': '2026-11-10', 'uren_slaap': 7.5, 'awake_minutes': 20, 'stemming_hoog': 6});
    await db.upsertDailyLog({'date': '2026-11-11', 'uren_slaap': 6.0, 'awake_minutes': 45, 'stemming_laag': 4});
    await db.insertSrmActivity('2026-11-10', 'Opstaan', '07:30', 4, null, targetTime: '07:00');
    final medId = await db.insertMedicationConfig('Olanzapine', '2.5', 'mg', reminderEnabled: false);
    await db.insertMedicationIntake('2026-11-10', medId, 1);
    await Hive.box('daily_dagboek').put('2026-11-10', {'datum': '2026-11-10', 'tekst': 'Rustige dag'});
    await Hive.box('medical_appointments')
        .put('appt1', {'id': 'appt1', 'datum': '2026-11-25', 'titel': 'Psychiater'});
    await Hive.box('weight_logs')
        .put('2026-11-10', {'date': '2026-11-10', 'weight_kg': 82.5});

    // Export (exact zoals het delen/download pad dat doet).
    final backup = await BackupService.exportAllData();
    expect(backup['data'], isNotNull);
    expect(backup['app_version'], isNot('1.0.0'));
    final data = Map<String, dynamic>.from(backup['data'] as Map);
    expect(data.containsKey('daily_logs'), isTrue);
    expect(data.containsKey('medication_config'), isTrue);
    expect(data.keys.where((k) => k.startsWith('sqlite_')), isEmpty,
        reason: 'geen dubbele legacy sqlite_*-secties meer in nieuwe exports');

    // Alles wissen.
    for (final naam in _boxen) {
      await Hive.box(naam).clear();
    }
    expect(await db.getDailyLogs(), isEmpty);

    // Restore.
    final failures = await BackupService.restoreFromData(backup);
    expect(failures, isEmpty, reason: 'secties mislukt: $failures');

    // Verifieer inhoud.
    final settings = await db.getSettings();
    expect(settings?['username'], 'Daan');
    expect(settings?['target_slaap'], '23:00');

    final logs = await db.getDailyLogs();
    expect(logs.length, 2);
    final log1 = logs.firstWhere((l) => l['date'] == '2026-11-10');
    expect(log1['uren_slaap'].toString(), '7.5');

    final srm = await db.getSrmActivities('2026-11-10');
    expect(srm.any((a) => a['activity_type'] == 'Opstaan'), isTrue);

    final configs = await db.getMedicationConfigs();
    expect(configs.any((c) => c['naam'] == 'Olanzapine'), isTrue);

    final intakes = await db.getMedicationIntakeRange('2026-11-01', '2026-11-30');
    expect(intakes, isNotEmpty);

    expect(Hive.box('daily_dagboek').get('2026-11-10'), isNotNull);
    expect(Hive.box('medical_appointments').get('appt1'), isNotNull);
    expect(Hive.box('weight_logs').get('2026-11-10'), isNotNull);
  });

  test('een kapotte sectie blokkeert de rest niet en wordt gerapporteerd', () async {
    final db = HiveDatabaseHelper.instance;
    await db.upsertDailyLog({'date': '2026-11-10', 'uren_slaap': 7.5});

    final backup = await BackupService.exportAllData();
    // Verniel één box-sectie in de backup zelf (zelfde map-object als backup['data']).
    (backup['data'] as Map)['weight_logs'] = {'bad': 'geen-map', 'worse': 42};
    // Lokale boxes leegmaken om te zien dat alles netjes wordt hersteld/overgeslagen.
    await Hive.box('daily_logs').clear();
    await Hive.box('weight_logs').clear();

    final failures = await BackupService.restoreFromData(backup);
    expect(failures, contains('weight_logs'));
    // daily_logs moet wél hersteld zijn.
    final logs = await db.getDailyLogs();
    expect(logs.length, 1);
  });

  test('alle 15 Hive-boxes overleven export -> wis -> restore incl. int-sleutels', () async {
    final db = HiveDatabaseHelper.instance;

    final crisisId = await db.insertCrisisPlanSection({
      'section': 'waarschuwing',
      'content': 'Minder dan 5 uur slaap',
      'sort_order': 1,
    });
    final checklistId = await db.insertProdromalSign({
      'category': 'manie',
      'sign': 'Sneller praten',
      'sort_order': 1,
      'enabled': 1,
    });
    await db.insertProdromalLog({
      'date': '2026-11-10',
      'checklist_id': checklistId,
      'present': 1,
      'severity': 2,
    });
    final episodeId = await db.insertEpisode({
      'episode_type': 'hypomanie',
      'start_date': '2026-11-01',
      'severity': 2,
    });
    await db.upsertMoodAssessment({
      'date': '2026-11-10',
      'q1': 2,
      'q2': 1,
      'q3': 1,
      'q4': 2,
      'q5': 1,
    });
    final medId = await db.insertMedicationConfig('Lithium', '400', 'mg');
    await db.insertMedicationSchedule(medId, '21:00', '1,2,3,4,5,6,7');
    final apptId = await db.insertMedicalAppointment({
      'title': 'Controle',
      'appointment_date': '2026-12-01',
      'appointment_time': '10:00',
    });

    final backup = await BackupService.exportAllData();
    final exportedData = Map<String, dynamic>.from(backup['data'] as Map);
    for (final naam in [
      'crisis_plan',
      'prodromal_checklist',
      'prodromal_logs',
      'episode_logs',
      'mood_assessment',
      'medication_schedule',
      'medical_appointments',
    ]) {
      expect(exportedData.containsKey(naam), isTrue,
          reason: 'box $naam moet in de backup zitten');
    }

    await db.clearAllData();
    expect(await db.getCrisisPlan(), isEmpty);
    expect(await db.getProdromalChecklist(), isEmpty);
    expect(await db.getEpisodes(), isEmpty);
    expect(await db.getMoodAssessment('2026-11-10'), isNull);

    final failures = await BackupService.restoreFromData(backup);
    expect(failures, isEmpty, reason: 'secties mislukt: $failures');

    expect((await db.getCrisisPlan()).length, 1);
    expect((await db.getProdromalChecklist()).length, 1);
    expect((await db.getProdromalLogs('2026-11-10')).length, 1);
    expect((await db.getEpisodes()).length, 1);
    expect((await db.getMoodAssessment('2026-11-10'))?['q4'], 2);

    // Int-sleutels moeten direct na restore bruikbaar zijn voor update/delete.
    expect(await db.endEpisode(episodeId, '2026-11-12'), 1);
    expect((await db.getEpisodes()).single['end_date'], '2026-11-12');
    await db.deleteCrisisPlanSection(crisisId);
    expect(await db.getCrisisPlan(), isEmpty);
    await db.deleteMedicalAppointment(apptId);
    expect(await db.getMedicalAppointments(), isEmpty);
  });

  test('clearAllData wist alle 15 Hive-boxes zonder uitzondering', () async {
    final db = HiveDatabaseHelper.instance;
    for (final naam in HiveDatabaseHelper.alleBoxNamen) {
      await Hive.box(naam).put('test_key', {'box': naam});
      expect(Hive.box(naam).isNotEmpty, isTrue);
    }

    await db.clearAllData();

    for (final naam in HiveDatabaseHelper.alleBoxNamen) {
      expect(Hive.box(naam).isEmpty, isTrue,
          reason: 'clearAllData() moet ook box "$naam" legen');
    }
  });

  test('maybeAutoBackup met force=true doet niets als frequentie op uit staat', () async {
    final db = HiveDatabaseHelper.instance;
    await db.updateSettingsMap({BackupService.autoBackupFreqKey: BackupService.freqUit});
    final made = await BackupService.maybeAutoBackup(force: true);
    expect(made, isFalse);
  });
}
