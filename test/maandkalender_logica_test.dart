import 'package:flutter_test/flutter_test.dart';
import 'package:ritme/utils/maandkalender_logica.dart';

void main() {
  group('datumAlsSleutel', () {
    test('padt maand en dag naar twee cijfers', () {
      expect(datumAlsSleutel(DateTime(2026, 9, 5)), '2026-09-05');
      expect(datumAlsSleutel(DateTime(2026, 12, 31)), '2026-12-31');
      expect(datumAlsSleutel(DateTime(2026, 1, 1)), '2026-01-01');
    });
  });

  group('maandCellen', () {
    test('september 2026 begint op dinsdag → één leidende lege cel', () {
      final weken = maandCellen(DateTime(2026, 9));
      expect(weken.first, hasLength(7));
      expect(weken.first.first, isNull);
      expect(weken.first[1], DateTime(2026, 9, 1));
    });

    test('raster is altijd volle weken en bevat elke dag één keer', () {
      for (final maand in [
        DateTime(2026, 2),
        DateTime(2026, 9),
        DateTime(2027, 11),
      ]) {
        final weken = maandCellen(maand);
        for (final week in weken) {
          expect(week, hasLength(7));
        }
        final dagen = [
          for (final week in weken)
            for (final dag in week)
              if (dag != null) dag,
        ];
        final verwacht = DateTime(maand.year, maand.month + 1, 0).day;
        expect(dagen, hasLength(verwacht));
        expect(dagen.first.day, 1);
        expect(dagen.last.day, verwacht);
      }
    });
  });

  group('dagcijfersPerDatum', () {
    test('neemt scoren > 0 over en slaat 0/ontbrekend over', () {
      final uit = dagcijfersPerDatum([
        {'date': '2026-09-05', 'score': 4},
        {'date': '2026-09-06', 'score': 0},
        {'date': '2026-09-07'},
        {'date': '', 'score': 3},
        {'date': '2026-09-08', 'score': 2.0},
      ]);
      expect(uit, {
        '2026-09-05': 4,
        '2026-09-08': 2,
      });
    });
  });

  group('dagcijferDekking', () {
    test('loopt op van 1 naar 5 en is erbuiten 0', () {
      final waarden = [for (var s = 1; s <= 5; s++) dagcijferDekking(s)];
      for (var i = 1; i < waarden.length; i++) {
        expect(waarden[i], greaterThan(waarden[i - 1]));
      }
      expect(dagcijferDekking(0), 0);
      expect(dagcijferDekking(6), 0);
    });
  });
}
