/// Pure logica voor de maandkalender (dagcijfers per datum, raster en
/// kleurdekking). Zonder Flutter-imports zodat dit unit-testbaar is.

library;

/// Datum-sleutel 'yyyy-MM-dd' — het formaat waarin dagboek-rijen hun `date`
/// bewaren (gelijk aan de rest van de app).
String datumAlsSleutel(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}'
    '-${d.month.toString().padLeft(2, '0')}'
    '-${d.day.toString().padLeft(2, '0')}';

/// Dagcellen van een maand als rasterweken (7 kolommen, maandag eerst —
/// NL-conventie). Lege cellen (kop/voet) zijn `null`.
List<List<DateTime?>> maandCellen(DateTime maand) {
  final eerste = DateTime(maand.year, maand.month, 1);
  final dagenInMaand = DateTime(maand.year, maand.month + 1, 0).day;
  final offset = (eerste.weekday + 6) % 7; // maandag = kolom 0
  final cellen = <DateTime?>[
    for (var i = 0; i < offset; i++) null,
    for (var d = 1; d <= dagenInMaand; d++) DateTime(maand.year, maand.month, d),
  ];
  while (cellen.length % 7 != 0) {
    cellen.add(null);
  }
  final weken = <List<DateTime?>>[];
  for (var i = 0; i < cellen.length; i += 7) {
    weken.add(cellen.sublist(i, i + 7));
  }
  return weken;
}

/// Dagcijfers per datum-sleutel uit dagboek-rijen (score 0 of ontbrekend
/// wordt overgeslagen — "geen data" toont nooit een misleidende nul).
Map<String, int> dagcijfersPerDatum(List<Map<String, dynamic>> dagboekRijen) {
  final uit = <String, int>{};
  for (final rij in dagboekRijen) {
    final date = (rij['date'] ?? '') as String;
    final score = (rij['score'] as num?)?.toInt() ?? 0;
    if (date.isNotEmpty && score > 0) {
      uit[date] = score;
    }
  }
  return uit;
}

/// Dekkingswaarde (0..1) voor de dagcel-kleur bij een dagcijfer 1..5.
/// Eén kleur met oplopende dekking: geen goed/fout-oordeel (eMoods-idee van
/// "blauwtinten zonder oordeel"), en het cijfer staat óók in de cel zodat
/// kleur nooit de enige informatiedrager is.
double dagcijferDekking(int score) {
  switch (score) {
    case 1:
      return 0.16;
    case 2:
      return 0.30;
    case 3:
      return 0.45;
    case 4:
      return 0.62;
    case 5:
      return 0.80;
    default:
      return 0;
  }
}

/// Kolomkoppen maandag t/m zondag als korte dagcodes (1-indexig: 1 = ma).
const List<int> weekdagCodes = [1, 2, 3, 4, 5, 6, 7];
