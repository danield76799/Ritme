// Tests voor de stemming-sparkline van het dashboard: één waarde per unieke
// dag, SRM-schaal -5..+5, chronologisch, hoogstens 14 dagen.
//
// Deze waarden voeden de compacte "Stemming Trend"-tegel (zoals de SRT-tegel).
// De dagselectie moet kloppen met de grote stemminggrafiek eronder: eerste
// log per dag wint, oude 0-100-waarden worden omgerekend.

import 'package:flutter_test/flutter_test.dart';

import 'package:ritme/utils/stemming_waarden.dart';

void main() {
  group('stemmingSparklineWaarden', () {
    test('is leeg zonder logs', () {
      expect(stemmingSparklineWaarden(const []), isEmpty);
    });

    test('neemt één waarde per dag: de eerste (nieuwste) log wint', () {
      final waarden = stemmingSparklineWaarden([
        {'date': '2026-11-30', 'stemming_hoog': 2.0}, // nieuwste voor deze dag
        {'date': '2026-11-30', 'stemming_hoog': -1.0}, // oudere dubbele
        {'date': '2026-11-29', 'stemming_hoog': 0.5},
      ]);
      expect(waarden, [0.5, 2.0]);
    });

    test('sorteert chronologisch (oud → nieuw) hoe de logs ook binnenkomen', () {
      final waarden = stemmingSparklineWaarden([
        {'date': '2026-11-28', 'stemming_hoog': -1.0},
        {'date': '2026-11-30', 'stemming_hoog': 1.0},
        {'date': '2026-11-29', 'stemming_hoog': 0.0},
      ]);
      expect(waarden, [-1.0, 0.0, 1.0]);
    });

    test('converteert oude 0-100-waarden naar de SRM-schaal', () {
      final waarden = stemmingSparklineWaarden([
        {'date': '2026-11-29', 'stemming_hoog': 80}, // → 3.0
        {'date': '2026-11-30', 'stemming_hoog': 20}, // → -3.0
      ]);
      expect(waarden, [3.0, -3.0]);
    });

    test('leeft SRM-waarden van stringvelden', () {
      final waarden = stemmingSparklineWaarden([
        {'date': '2026-11-30', 'stemming_hoog': '1.5'},
        {'date': '2026-11-29', 'stemming_hoog': 'geen getal'}, // → 0.0
      ]);
      expect(waarden, [0.0, 1.5]);
    });

    test('laat de laatste [maxDagen] dagen staan', () {
      // Waarden binnen -5..+5 zodat de 0-100-conversie niet aanslaat.
      final logs = [
        for (int i = 0; i < 20; i++)
          {
            'date': '2026-11-${(i + 1).toString().padLeft(2, '0')}',
            'stemming_hoog': (i - 10) / 2,
          },
      ];
      final waarden = stemmingSparklineWaarden(logs);
      expect(waarden.length, 14);
      expect(waarden.first, -2.0); // dag 7 (0-indexed 6) is de oudste resterende
      expect(waarden.last, 4.5);
    });

    test('negeert logs zonder datum', () {
      final waarden = stemmingSparklineWaarden([
        {'date': '', 'stemming_hoog': 3.0},
        {'stemming_hoog': 3.0},
        {'date': '2026-11-30', 'stemming_hoog': 1.0},
      ]);
      expect(waarden, [1.0]);
    });
  });
}
