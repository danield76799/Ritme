// Tests voor de dagselectie van de slaaptrend (grafiek + sparkline).
//
// De slaaptrend-grafiek (weekly_sleep_chart.dart) toont 7 of 14 dagen zoals de
// stemminggrafiek. De selectie moet: chronologisch, hoogstens [maxDagen]
// unieke dagen, en dagen zonder slaap overslaan.

import 'package:flutter_test/flutter_test.dart';

import 'package:ritme/utils/slaap_waarden.dart';

void main() {
  group('slaapTrendPunten', () {
    test('is leeg zonder slaapdata', () {
      expect(slaapTrendPunten(const {}), isEmpty);
    });

    test('sorteert chronologisch en neemt de laatste [maxDagen] dagen', () {
      final punten = slaapTrendPunten({
        for (int i = 1; i <= 20; i++)
          '2026-11-${i.toString().padLeft(2, '0')}': i / 10,
      });
      expect(punten.length, 14);
      expect(punten.first.key, '2026-11-07');
      expect(punten.last.key, '2026-11-20');
    });

    test('honoreert een gekozen periode van 7 dagen', () {
      final punten = slaapTrendPunten(
        {
          for (int i = 1; i <= 10; i++)
            '2026-11-${i.toString().padLeft(2, '0')}': 7.0,
        },
        maxDagen: 7,
      );
      expect(punten.length, 7);
      expect(punten.first.key, '2026-11-04');
    });

    test('laat dagen zonder slaapwaarde weg', () {
      final punten = slaapTrendPunten({
        '2026-11-28': 7.5,
        '2026-11-29': 0, // niet gelogd
        '2026-11-30': 8.0,
      });
      expect(punten.map((p) => p.key), ['2026-11-28', '2026-11-30']);
      expect(punten.map((p) => p.value), [7.5, 8.0]);
    });

    test('behoudt de urenwaarden ongewijzigd', () {
      final punten = slaapTrendPunten({
        '2026-11-29': 6.25,
        '2026-11-30': 7.0,
      });
      expect(punten.first.value, 6.25);
      expect(punten.last.value, 7.0);
    });
  });
}
