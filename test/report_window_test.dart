import 'package:flutter_test/flutter_test.dart';
import 'package:ritme/services/report_window.dart';

void main() {
  group('ReportWindow', () {
    test('afgeronde dagen en lopende dag', () {
      final w = ReportWindow(
        startDate: DateTime(2026, 10, 29),
        endDate: DateTime(2026, 11, 27),
        generatedAt: DateTime(2026, 11, 27, 18, 33),
      );

      expect(w.totalCalendarDays, 30);
      expect(w.hasOngoingDay, isTrue);
      expect(w.completedDays, 29);
    });

    test('periode die vóór vandaag eindigt is volledig afgerond', () {
      final w = ReportWindow(
        startDate: DateTime(2026, 10, 29),
        endDate: DateTime(2026, 11, 26),
        generatedAt: DateTime(2026, 11, 27, 9),
      );

      expect(w.totalCalendarDays, 29);
      expect(w.hasOngoingDay, isFalse);
      expect(w.completedDays, 29);
    });

    test('doses vóór nu zijn verstreken, doses erna niet', () {
      final w = ReportWindow(
        startDate: DateTime(2026, 11, 1),
        endDate: DateTime(2026, 11, 29),
        generatedAt: DateTime(2026, 11, 29, 18, 33),
      );

      expect(w.isDoseElapsed(DateTime(2026, 11, 29, 18, 0)), isTrue);
      expect(w.isDoseElapsed(DateTime(2026, 11, 29, 18, 33)), isTrue);
      expect(w.isDoseElapsed(DateTime(2026, 11, 29, 20, 45)), isFalse);
      expect(w.isDoseElapsed(DateTime(2026, 11, 29, 21, 0)), isFalse);
    });

    test('wintertijdovergang telt exact vier kalenderdagen', () {
      final w = ReportWindow(
        startDate: DateTime(2026, 10, 24),
        endDate: DateTime(2026, 10, 27),
        generatedAt: DateTime(2026, 10, 28, 9),
      );

      expect(w.totalCalendarDays, 4);
      expect(w.completedDays, 4);
    });
  });
}
