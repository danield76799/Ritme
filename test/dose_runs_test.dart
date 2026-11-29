import 'package:flutter_test/flutter_test.dart';
import 'package:ritme/services/dose_runs.dart';
import 'package:ritme/services/report_window.dart';

ReportWindow _window() => ReportWindow(
      startDate: DateTime(2026, 10, 31),
      endDate: DateTime(2026, 11, 12),
      generatedAt: DateTime(2026, 11, 13, 9),
    );

Map<String, String> _doses() {
  final m = <String, String>{};
  // 31-10 t/m 07-11: 1000 mg.
  for (var d = 31; d <= 31; d++) {
    m['2026-10-${d.toString().padLeft(2, '0')}'] = '1000';
  }
  for (var d = 1; d <= 7; d++) {
    m['2026-11-${d.toString().padLeft(2, '0')}'] = '1000';
  }
  // 08-11 t/m 12-11: 800 / 1000 afwisselend.
  final afwisselend = ['800', '1000', '800', '1000', '800'];
  for (var i = 0; i < 5; i++) {
    m['2026-11-${(8 + i).toString().padLeft(2, '0')}'] = afwisselend[i];
  }
  return m;
}

void main() {
  group('buildDoseRuns', () {
    test('middelste wijziging start op 08-11, niet op 07-11', () {
      final records = buildDailyDoseRecords(
        doseByDate: _doses(),
        window: _window(),
      );
      final runs = buildDoseRuns(records);

      expect(runs, hasLength(2));
      expect(runs.first.regimenLabel, '1000');
      expect(runs.first.startDate, DateTime.utc(2026, 10, 31));
      expect(runs.first.endDate, DateTime.utc(2026, 11, 7));
      expect(runs.last.regimenLabel, '800 / 1000');
      expect(runs.last.startDate, DateTime.utc(2026, 11, 8));
      expect(runs.last.endDate, DateTime.utc(2026, 11, 12));
      expect(runs.last.totalDays, 5);
      expect(runs.last.takenDays, 5);
      expect(runs.last.isAlternating, isTrue);
    });

    test('een gat in de datums splitst de run', () {
      final runs = buildDoseRuns([
        DailyDoseRecord(
            date: DateTime.utc(2026, 11, 1), regimenLabel: '800', taken: true),
        DailyDoseRecord(
            date: DateTime.utc(2026, 11, 2), regimenLabel: '800', taken: true),
        DailyDoseRecord(
            date: DateTime.utc(2026, 11, 4), regimenLabel: '800', taken: true),
      ]);

      expect(runs, hasLength(2));
      expect(runs.first.totalDays, 2);
      expect(runs.last.startDate, DateTime.utc(2026, 11, 4));
    });

    test('enkele dag en lege lijst', () {
      expect(buildDoseRuns(const []), isEmpty);
      final runs = buildDoseRuns([
        DailyDoseRecord(
            date: DateTime.utc(2026, 11, 1), regimenLabel: '800', taken: false),
      ]);
      expect(runs.single.totalDays, 1);
      expect(runs.single.takenDays, 0);
    });
  });
}
