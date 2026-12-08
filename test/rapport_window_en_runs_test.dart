import 'package:flutter_test/flutter_test.dart';
import 'package:ritme/service_locator.dart';
import 'package:ritme/services/rapport_generator.dart';

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class TestDb implements DatabaseRepository {
  TestDb({
    this.logs = const [],
    this.srm = const [],
    this.diary = const [],
    this.configs = const [],
    this.schedules = const [],
    this.intakes = const [],
  });

  final List<Map<String, dynamic>> logs;
  final List<Map<String, dynamic>> srm;
  final List<Map<String, dynamic>> diary;
  final List<Map<String, dynamic>> configs;
  final List<Map<String, dynamic>> schedules;
  final List<Map<String, dynamic>> intakes;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');

  @override
  Future<Map<String, dynamic>?> getSettings() async => {'username': 'Test'};

  @override
  Future<List<Map<String, dynamic>>> getDailyLogs() async => logs;

  @override
  Future<List<Map<String, dynamic>>> getSrmActivitiesRange(
          String startDate, String endDate) async =>
      srm;

  @override
  Future<List<Map<String, dynamic>>> getDagboekRange(
          String startDate, String endDate) async =>
      diary;

  @override
  Future<List<Map<String, dynamic>>> getMedicationConfigsAll() async => configs;

  @override
  Future<List<Map<String, dynamic>>> getMedicationSchedules() async =>
      schedules;

  @override
  Future<List<Map<String, dynamic>>> getMedicationIntakeRange(
          String startDate, String endDate) async =>
      intakes;

  @override
  Future<List<Map<String, dynamic>>> getMedicationIntakeForMedication(
          int medicationId) async =>
      intakes.where((r) => r['medication_id'] == medicationId).toList();

  @override
  Future<List<Map<String, dynamic>>> getMoodAssessmentRange(
          String startDate, String endDate) async =>
      [];

  @override
  Future<List<Map<String, dynamic>>> getEpisodes(
          {String? type, int limit = 50}) async =>
      [];

  @override
  Future<Map<String, dynamic>?> getLatestMedicationLevel(
          int medicationId) async =>
      null;

  @override
  Future<List<Map<String, dynamic>>> getRecentProdromalTrends(int days) async =>
      [];

  @override
  Future<List<Map<String, dynamic>>> getCrisisPlan() async => [];
}

Future<String> _gen({
  required DateTime start,
  required DateTime end,
  required DateTime now,
  List<Map<String, dynamic>> logs = const [],
  List<Map<String, dynamic>> configs = const [],
  List<Map<String, dynamic>> schedules = const [],
  List<Map<String, dynamic>> intakes = const [],
}) {
  setDbForTesting(TestDb(
    logs: logs,
    configs: configs,
    schedules: schedules,
    intakes: intakes,
  ));
  return RapportGenerator.instance.generateLCMReport(
    localeCode: 'nl',
    now: now,
    startDate: start,
    endDate: end,
  );
}

void main() {
  test('18:33 op de lopende dag: 29 afgeronde dagen en avonddoses gepland',
      () async {
    final vandaag = DateTime(2026, 11, 29);
    final start = DateTime(2026, 10, 31);
    final logs = <Map<String, dynamic>>[];
    final intakes = <Map<String, dynamic>>[];
    for (var i = 1; i <= 29; i++) {
      final d = DateTime(vandaag.year, vandaag.month, vandaag.day - i);
      logs.add({'date': _iso(d), 'stemming_hoog': 0});
      for (final id in [1, 2]) {
        intakes.add({
          'medication_id': id,
          'date': _iso(d),
          'aantal_ingenomen': 1,
          'dosering': id == 1 ? '1000' : '100',
        });
      }
    }

    final md = await _gen(
      start: start,
      end: vandaag,
      now: DateTime(2026, 11, 29, 18, 33),
      logs: logs,
      configs: [
        {'id': 1, 'naam': 'Lithium', 'dosering': '1000', 'eenheid': 'mg'},
        {'id': 2, 'naam': 'Quetiapine', 'dosering': '100', 'eenheid': 'mg'},
      ],
      schedules: [
        {
          'id': 11,
          'medication_id': 1,
          'reminder_time': '20:45',
          'days_of_week': '1,2,3,4,5,6,7',
        },
        {
          'id': 12,
          'medication_id': 2,
          'reminder_time': '21:00',
          'days_of_week': '1,2,3,4,5,6,7',
        },
      ],
      intakes: intakes,
    );

    expect(md, contains('29 afgeronde dagen + lopende dag (30 kalenderdagen)'));
    // Eerlijke compleetheid: alleen stemming is gelogd (geen slaap), dus
    // géén '100% compleet' maar de uitsplitsing.
    expect(md, contains('| **Dagen actief gelogd** | 29 / 29 afgeronde dagen (stemming 29/29, slaap 0/29)'));
    expect(
      md,
      contains('| **Vaste medicatie** | 58 / 58 verstreken doses (100%) · 2 gepland vanavond |'),
    );
    // De avonddoses van vandaag zijn nog niet verstreken en dus niet gemist.
    expect(md, contains('**Lithium** — 29/29 doses (100%)'));
    expect(md, contains('**Quetiapine** — 29/29 doses (100%)'));
    expect(md, isNot(contains('Gemist op:')));
  });

  test('wijziging halverwege de week start op 08-11 in week én verloop',
      () async {
    final intakes = <Map<String, dynamic>>[];
    // 31-10 t/m 07-11: 1000 mg.
    for (var d = 31; d <= 31; d++) {
      intakes.add({'medication_id': 1, 'date': '2026-10-$d',
        'aantal_ingenomen': 1, 'dosering': '1000'});
    }
    for (var d = 1; d <= 7; d++) {
      intakes.add({'medication_id': 1,
        'date': '2026-11-${d.toString().padLeft(2, '0')}',
        'aantal_ingenomen': 1, 'dosering': '1000'});
    }
    // 08-11 t/m 12-11: 800 / 1000 afwisselend.
    final afwisselend = ['800', '1000', '800', '1000', '800'];
    for (var i = 0; i < 5; i++) {
      intakes.add({'medication_id': 1,
        'date': '2026-11-${(8 + i).toString().padLeft(2, '0')}',
        'aantal_ingenomen': 1, 'dosering': afwisselend[i]});
    }

    final md = await _gen(
      start: DateTime(2026, 11, 2),
      end: DateTime(2026, 11, 12),
      now: DateTime(2026, 11, 13, 9),
      configs: [
        {'id': 1, 'naam': 'Lithium', 'dosering': '1000', 'eenheid': 'mg'},
      ],
      schedules: [
        {'id': 11, 'medication_id': 1, 'reminder_time': '08:00',
         'days_of_week': '1,2,3,4,5,6,7'},
      ],
      intakes: intakes,
    );

    // Verloop: de wijziging begint op 08-11, niet op 07-11.
    expect(md, contains('02-11 t/m 07-11: 1000 mg (6/6 ingenomen)'));
    expect(
      md,
      contains('08-11 t/m 12-11: 800 / 1000 mg afwisselend (5/5 ingenomen)'),
    );

    // Weekoverzicht: dezelfde startdatum als het verloop.
    final week = md.split('| 06-11 t/m 12-11 |')[1].split('\n').first;
    expect(week, contains('*08-11: Lithium → 800 / 1000 mg (afwisselend)*'));
    expect(week, isNot(contains('07-11: Lithium')));
  });
}
