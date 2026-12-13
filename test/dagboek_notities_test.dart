import 'package:flutter_test/flutter_test.dart';
import 'package:ritme/utils/dagboek_notities.dart';

void main() {
  group('DagboekNotitie', () {
    test('encode/decode roundtrip blijft gelijk', () {
      const notities = [
        DagboekNotitie(tijd: '07:30', tekst: 'Opgestaan'),
        DagboekNotitie(tijd: '15:04', tekst: 'Omslag gevoeld'),
      ];
      final tekst = notitiesAlsTekst(notities);
      expect(notitiesUitTekst(tekst), notities);
    });

    test('decode: null, leeg of kapotte invoer geeft lege lijst', () {
      expect(notitiesUitTekst(null), isEmpty);
      expect(notitiesUitTekst(''), isEmpty);
      expect(notitiesUitTekst('  '), isEmpty);
      expect(notitiesUitTekst('{geen json'), isEmpty);
      expect(notitiesUitTekst('{"a":1}'), isEmpty);
      expect(notitiesUitTekst('[1, 2, 3]'), isEmpty);
    });

    test('decode negeert onbekende velden en mist tijd/tekst netjes', () {
      final lijst = notitiesUitTekst('[{"tijd":"10:00","tekst":"hoi","x":1},{}]');
      expect(lijst, hasLength(2));
      expect(lijst[0], const DagboekNotitie(tijd: '10:00', tekst: 'hoi'));
      expect(lijst[1], const DagboekNotitie(tijd: '', tekst: ''));
    });

    test('toevoegen houdt de lijst chronologisch op tijd', () {
      var lijst = const [DagboekNotitie(tijd: '15:00', tekst: 'middag')];
      lijst = notitieToevoegen(lijst, tijd: '07:00', tekst: 'ochtend');
      lijst = notitieToevoegen(lijst, tijd: '22:00', tekst: 'avond');
      expect(lijst.map((n) => n.tijd), ['07:00', '15:00', '22:00']);
    });

    test('verwijderen op ongeldige index laat de lijst ongemoeid', () {
      const lijst = [DagboekNotitie(tijd: '07:00', tekst: 'a')];
      expect(notitieVerwijderen(lijst, -1), lijst);
      expect(notitieVerwijderen(lijst, 3), lijst);
      expect(notitieVerwijderen(lijst, 0), isEmpty);
    });

    test('tijdstip van moment wordt gepad', () {
      expect(notitieTijdVanMoment(DateTime(2026, 9, 5, 7, 5)), '07:05');
      expect(notitieTijdVanMoment(DateTime(2026, 9, 5, 23, 59)), '23:59');
    });
  });

  group('dagboekMetNotities', () {
    test('behoudt score en tekst en voegt notities-veld toe', () {
      final rij = {
        'date': '2026-09-05',
        'score': 4,
        'tekst': 'dag',
        'toekomstigVeld': 'blijft',
      };
      final merged = dagboekMetNotities(rij, const [
        DagboekNotitie(tijd: '09:00', tekst: 'noot'),
      ]);
      expect(merged['score'], 4);
      expect(merged['tekst'], 'dag');
      expect(merged['toekomstigVeld'], 'blijft');
      expect(
        notitiesUitTekst(merged['notities'] as String),
        const [DagboekNotitie(tijd: '09:00', tekst: 'noot')],
      );
    });

    test('lege notitelijst wist het veld (rij blijft geldig)', () {
      final merged = dagboekMetNotities({
        'date': '2026-09-05',
        'notities': '[{"tijd":"09:00","tekst":"weg"}]',
      }, const []);
      expect(merged.containsKey('notities'), isFalse);
      expect(merged['date'], '2026-09-05');
    });
  });
}
