// LCM-rapport: aanscherpingen rapportagelogica + edge cases.
//
// 1. PRN-innames met lege dagen ertussen triggeren géén Medicatiewijziging,
//    maar wel een wekelijkse PRN-telling en dosering in het medicatieverloop.
// 2. Variërende PRN-doseringen binnen één periode worden per dosering getoond.
// 3. Onvolledige weken krijgen '(lopend, Xd)' / '(Xd)' in de Week-kolom.
// 4. De kolom 'Laatste 7 dagen' berekent correct en toont '–' zonder data.
// 5. Dagboek-kopregels tonen dagcijfers en laten ontbrekende waarden weg.
// 6. Medicatie-trouw vs Stemming klapt in bij 100% trouw (n=0 lage bucket).
// 7. Bipolaire schalen hebben consequent een +-teken (0.0 zonder teken).

import 'package:flutter_test/flutter_test.dart';
import 'package:ritme/service_locator.dart';
import 'package:ritme/services/rapport_generator.dart';

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class FakeRapportDb implements DatabaseRepository {
  FakeRapportDb({
    this.dailyLogs = const [],
    this.configs = const [],
    this.schedules = const [],
    this.intakes = const [],
    this.dagboek = const [],
    this.assessments = const [],
    this.srm = const [],
  });

  final List<Map<String, dynamic>> dailyLogs;
  final List<Map<String, dynamic>> configs;
  final List<Map<String, dynamic>> schedules;
  final List<Map<String, dynamic>> intakes;
  final List<Map<String, dynamic>> dagboek;
  final List<Map<String, dynamic>> assessments;
  final List<Map<String, dynamic>> srm;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');

  @override
  Future<Map<String, dynamic>?> getSettings() async => {'username': 'Test'};

  @override
  Future<List<Map<String, dynamic>>> getDailyLogs() async => dailyLogs;

  @override
  Future<List<Map<String, dynamic>>> getSrmActivitiesRange(
          String startDate, String endDate) async =>
      srm;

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
      intakes
          .where((r) => r['medication_id'] == medicationId)
          .toList();

  @override
  Future<List<Map<String, dynamic>>> getDagboekRange(
          String startDate, String endDate) async =>
      dagboek;

  @override
  Future<List<Map<String, dynamic>>> getMoodAssessmentRange(
          String startDate, String endDate) async =>
      assessments;

  @override
  Future<List<Map<String, dynamic>>> getEpisodes(
          {String? type, int limit = 50}) async =>
      const [];

  @override
  Future<Map<String, dynamic>?> getLatestMedicationLevel(
          int medicationId) async =>
      null;

  @override
  Future<List<Map<String, dynamic>>> getRecentProdromalTrends(int days) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> getCrisisPlan() async => const [];
}

/// PRN-middel (geen schema) met innames met gaten ertussen.
List<Map<String, dynamic>> _prnConfig() => [
      {'id': 1, 'naam': 'Olanzapine', 'dosering': '2.5', 'eenheid': 'mg'},
    ];

Map<String, dynamic> _prnInname(DateTime d, {String dosis = '2.5', int n = 1}) =>
    {
      'medication_id': 1,
      'date': _iso(d),
      'aantal_ingenomen': n,
      'dosering': dosis,
    };

void main() {
  group('1+2. PRN valt buiten de dose-diff maar blijft zichtbaar', () {
    test('PRN-inname na een lege dag is geen Medicatiewijziging', () async {
      final vandaag = DateTime(2026, 12, 9, 12);
      DateTime dag(int n) => DateTime(2026, 12, n);
      setDbForTesting(FakeRapportDb(
        configs: _prnConfig(),
        // Innames met lege dagen ertussen (02-12, 04-12, 08-12).
        intakes: [
          _prnInname(dag(2)),
          _prnInname(dag(4)),
          _prnInname(dag(8)),
        ],
      ));
      final md = await RapportGenerator.instance.generateLCMReport(
        localeCode: 'nl',
        now: vandaag,
        startDate: DateTime(2026, 11, 30),
        endDate: DateTime(2026, 12, 9),
      );

      // Geen enkele PRN-inname verschijnt als dosiswijziging.
      expect(md, isNot(contains('Olanzapine →')));
      // Wel een compacte weektelling per week.
      expect(md, contains('PRN: 2× Olanzapine (2.5 mg)'));
      expect(md, contains('PRN: 1× Olanzapine (2.5 mg)'));
      // En in het medicatieverloop staat de dosering altijd bij de innames.
      expect(md,
          contains('**Olanzapine** (PRN) — 2.5 mg — 3× ingenomen op: 08-12, 04-12, 02-12'));
    });

    test('variërende PRN-doseringen worden per dosering gegroepeerd', () async {
      final vandaag = DateTime(2026, 12, 9, 12);
      DateTime dag(int n) => DateTime(2026, 12, n);
      setDbForTesting(FakeRapportDb(
        configs: _prnConfig(),
        intakes: [
          _prnInname(dag(2), dosis: '2.5'),
          _prnInname(dag(3), dosis: '5'),
          _prnInname(dag(5), dosis: '2.5'),
          _prnInname(dag(7), dosis: '5'),
          _prnInname(dag(8), dosis: '2.5'),
        ],
      ));
      final md = await RapportGenerator.instance.generateLCMReport(
        localeCode: 'nl',
        now: vandaag,
        startDate: DateTime(2026, 11, 30),
        endDate: DateTime(2026, 12, 9),
      );

      // Kop met totaal, daaronder de dosering per groep met eigen datums.
      expect(md, contains('**Olanzapine** (PRN) — 5× ingenomen:'));
      expect(md,
          contains('  - 2.5 mg — 3× ingenomen op: 08-12, 05-12, 02-12'));
      expect(md, contains('  - 5 mg — 2× ingenomen op: 07-12, 03-12'));
    });
  });

  group('3. Onvolledige weken', () {
    test('lopende week en begin-restdagen krijgen het juiste label', () async {
      setDbForTesting(FakeRapportDb());
      final md = await RapportGenerator.instance.generateLCMReport(
        localeCode: 'nl',
        now: DateTime(2026, 12, 9, 12),
        startDate: DateTime(2026, 11, 30),
        endDate: DateTime(2026, 12, 9),
      );

      // Lopende week: 7 kalenderdagen, 6 afgerond (vandaag loopt nog).
      expect(md, contains('| 03-12 t/m 09-12 (lopend, 6d) |'));
      // Begin-restdagen: 09-11 t/m 10-11-stijl, hier 3 dagen.
      expect(md, contains('| 30-11 t/m 02-12 (3d) |'));
    });

    test('volledige weken zonder lopende dag krijgen géén label', () async {
      setDbForTesting(FakeRapportDb());
      final md = await RapportGenerator.instance.generateLCMReport(
        localeCode: 'nl',
        now: DateTime(2026, 12, 9, 12),
        startDate: DateTime(2026, 11, 30),
        endDate: DateTime(2026, 12, 6),
      );

      expect(md, contains('| 30-11 t/m 06-12 |'));
      expect(md, isNot(contains('(lopend')));
    });
  });

  group('4. Laatste 7 dagen', () {
    test('toont de recente waarde naast de periodewaarde', () async {
      final logs = <Map<String, dynamic>>[];
      // 15-11 t/m 21-11: stemming -2; 22-11 t/m 28-11: stemming +2.
      for (var d = 15; d <= 21; d++) {
        logs.add({'date': '2026-11-$d', 'stemming_hoog': -2});
      }
      for (var d = 22; d <= 28; d++) {
        logs.add({'date': '2026-11-$d', 'stemming_hoog': 2});
      }
      setDbForTesting(FakeRapportDb(dailyLogs: logs));
      final md = await RapportGenerator.instance.generateLCMReport(
        localeCode: 'nl',
        now: DateTime(2026, 11, 29, 12),
        startDate: DateTime(2026, 11, 15),
        endDate: DateTime(2026, 11, 29),
      );

      // Periode: 14 afgeronde dagen, gemiddelde 0.0. Laatste 7: +2.0.
      expect(md, contains('| **Gem. stemming** | 0.0 (n=14) | +2.0 (n=7) |'));
    });

    test('zonder data in de laatste 7 dagen verschijnt een streepje', () async {
      final logs = <Map<String, dynamic>>[];
      // Alleen de eerste vier dagen data; laatste 7 dagen leeg.
      for (var d = 15; d <= 18; d++) {
        logs.add({'date': '2026-11-$d', 'stemming_hoog': 0});
      }
      setDbForTesting(FakeRapportDb(dailyLogs: logs));
      final md = await RapportGenerator.instance.generateLCMReport(
        localeCode: 'nl',
        now: DateTime(2026, 11, 29, 12),
        startDate: DateTime(2026, 11, 15),
        endDate: DateTime(2026, 11, 29),
      );

      expect(md, contains('| **Gem. stemming** | 0.0 (n=4) | – |'));
    });
  });

  group('5. Dagboek-kopregels met dagcijfers', () {
    test('tonen dagcijfers en laten ontbrekende waarden weg', () async {
      setDbForTesting(FakeRapportDb(
        dailyLogs: [
          {'date': '2026-12-01', 'stemming_hoog': -1},
          {
            'date': '2026-12-03',
            'stemming_hoog': 1,
            'sleep_hours': 8.0,
          },
        ],
        srm: [
          {'date': '2026-12-03', 'p_score': 4, 'actual_time': '08:00'},
        ],
        dagboek: [
          {'date': '2026-12-01', 'score': 3, 'tekst': 'Druk op het werk'},
          {'date': '2026-12-03', 'tekst': 'Zonder score ingevuld'},
        ],
      ));
      final md = await RapportGenerator.instance.generateLCMReport(
        localeCode: 'nl',
        now: DateTime(2026, 12, 4, 12),
        startDate: DateTime(2026, 11, 30),
        endDate: DateTime(2026, 12, 4),
      );

      // Met score, maar zonder slaap/P-Score: die delen vallen weg, zonder
      // formatting-artefacten (geen '· ·', 'null' of lege haken).
      expect(md,
          contains('- **01-12-2026 — dagboek: 3/5 · stemming: -1.0**'));
      // Zonder score begint de kop met de beschikbare metrieken.
      expect(
        md,
        contains(
            '- **03-12-2026 — stemming: +1.0 · slaap: 8u 00m · P-Score: 4.0**'),
      );
      final koppen = md
          .split('\n')
          .where((l) => l.startsWith('- **0') && l.contains('2026'))
          .toList();
      for (final kop in koppen) {
        expect(kop, isNot(contains('null')));
        expect(kop, isNot(contains('· ·')));
        expect(kop, isNot(contains('()')));
      }
    });
  });

  group('6. Medicatie-trouw vs Stemming', () {
    test('klapt in tot één regel bij 100% trouw (geen lage bucket)', () async {
      final intakes = <Map<String, dynamic>>[];
      final logs = <Map<String, dynamic>>[];
      for (var d = 20; d <= 25; d++) {
        intakes.add({
          'medication_id': 1,
          'date': '2026-11-$d',
          'aantal_ingenomen': 1,
          'dosering': '800',
        });
        logs.add({'date': '2026-11-$d', 'stemming_hoog': 1});
      }
      setDbForTesting(FakeRapportDb(
        dailyLogs: logs,
        configs: [
          {'id': 1, 'naam': 'Lithium', 'dosering': '800', 'eenheid': 'mg'},
        ],
        schedules: [
          {
            'id': 10,
            'medication_id': 1,
            'reminder_time': '20:00',
            'days_of_week': '1,2,3,4,5,6,7',
          },
        ],
        intakes: intakes,
      ));
      final md = await RapportGenerator.instance.generateLCMReport(
        localeCode: 'nl',
        now: DateTime(2026, 11, 26, 12),
        startDate: DateTime(2026, 11, 20),
        endDate: DateTime(2026, 11, 26),
      );

      expect(md, isNot(contains('### Medicatie-trouw vs Stemming')));
      expect(md, contains('- **Medicatie-trouw vs Stemming**: Bij hoge trouw'));
      expect(md, contains('geen dagen met lage trouw in deze periode'));
      // Geen losse voetnoot die alleen de n herhaalt.
      expect(md, isNot(contains('zowel medicatietrouw als stemming')));
    });
  });

  group('7. Consistente +-tekens', () {
    test('alle bipolaire schalen in de stemmingscheck hebben een teken',
        () async {
      setDbForTesting(FakeRapportDb(assessments: [
        {
          'q1_stemming': 3,
          'q3_energie_detail': 1,
          'q4_slaapbehoefte': 2,
          'q5_gebeurtenis': -3,
          'gewogen_score': 2.5,
        },
        {
          'q1_stemming': 0,
          'q3_energie_detail': -1,
          'q4_slaapbehoefte': -2,
          'q5_gebeurtenis': 3,
          'gewogen_score': -1.5,
        },
      ]));
      final md = await RapportGenerator.instance.generateLCMReport(
        localeCode: 'nl',
        now: DateTime(2026, 12, 4, 12),
        startDate: DateTime(2026, 11, 30),
        endDate: DateTime(2026, 12, 4),
      );

      // Positief: +1.5; nul: 0.0 zonder teken; bandbreedte eveneens getekend.
      expect(md,
          contains('| **Stemming** (−4 t/m +4) | +1.5 | 0.0 – +3.0 |'));
      expect(
        md,
        contains('| **Belangrijke gebeurtenis** '
            '(−4 t/m +4 · −4 = uiterst negatief, +4 = uiterst positief) '
            '| 0.0 | -3.0 – +3.0 |'),
      );
      expect(
        md,
        contains('| **Slaapbehoefte** '
            '(−4 t/m +4 · − = meer slaapbehoefte, + = minder slaapbehoefte) '
            '| 0.0 | -2.0 – +2.0 |'),
      );
      expect(md,
          contains('| **Berekende stemming** (−5 t/m +5) | +0.5 | -1.5 – +2.5 |'));
    });
  });
}
