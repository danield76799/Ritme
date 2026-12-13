import 'dart:convert';

/// Eén tijdgenoteerde notitie bij een dagboekdag (eMoods-idee: door de dag
/// heen notities met tijdstip, naast de daginvulling).
///
/// Notities worden bewaard als JSON-tekst in het veld `notities` van de
/// bestaande dagboek-rij: Hive's backup-herstel stringifyt waarden, dus een
/// platte tekstvorm overleeft roundtrips (een lijst zou anders een
/// toString-acht worden). Toevoegend veld — oude rijen blijven geldig.
class DagboekNotitie {
  final String tijd; // 'HH:mm'
  final String tekst;

  const DagboekNotitie({required this.tijd, required this.tekst});

  Map<String, Object?> toJson() => {'tijd': tijd, 'tekst': tekst};

  factory DagboekNotitie.fromJson(Map<String, Object?> json) => DagboekNotitie(
        tijd: (json['tijd'] ?? '') as String,
        tekst: (json['tekst'] ?? '') as String,
      );

  @override
  bool operator ==(Object other) =>
      other is DagboekNotitie && other.tijd == tijd && other.tekst == tekst;

  @override
  int get hashCode => Object.hash(tijd, tekst);

  @override
  String toString() => 'DagboekNotitie($tijd, $tekst)';
}

/// Codeert notities als JSON-tekst voor opslag in de dagboek-rij.
String notitiesAlsTekst(List<DagboekNotitie> notities) =>
    jsonEncode([for (final n in notities) n.toJson()]);

/// Decodeert opgeslagen notities; onbekende of kapotte invoer geeft een lege
/// lijst (nooit gooien — data gaat nooit verloren, alleen niet getoond).
List<DagboekNotitie> notitiesUitTekst(String? bron) {
  if (bron == null || bron.trim().isEmpty) return [];
  try {
    final decoded = jsonDecode(bron);
    if (decoded is! List) return [];
    return [
      for (final e in decoded)
        if (e is Map) DagboekNotitie.fromJson(Map<String, Object?>.from(e)),
    ];
  } catch (_) {
    return [];
  }
}

/// Voegt een notitie toe en houdt de lijst chronologisch op tijd.
List<DagboekNotitie> notitieToevoegen(
  List<DagboekNotitie> notities, {
  required String tijd,
  required String tekst,
}) {
  final lijst = [...notities, DagboekNotitie(tijd: tijd, tekst: tekst)];
  lijst.sort((a, b) => a.tijd.compareTo(b.tijd));
  return lijst;
}

/// Verwijdert een notitie op index; ongeldige index geeft de lijst ongewijzigd
/// terug (immutabele stijl).
List<DagboekNotitie> notitieVerwijderen(
  List<DagboekNotitie> notities,
  int index,
) {
  if (index < 0 || index >= notities.length) return [...notities];
  final lijst = [...notities]..removeAt(index);
  return lijst;
}

/// 'HH:mm' van een moment, gepad (07:05).
String notitieTijdVanMoment(DateTime moment) =>
    '${moment.hour.toString().padLeft(2, '0')}'
    ':${moment.minute.toString().padLeft(2, '0')}';

/// Merge notities in een bestaande dagboek-rij zonder score/tekst te raken.
/// Lege lijst wist het veld bewust niet uit de rij-history maar laat het weg.
Map<String, dynamic> dagboekMetNotities(
  Map<String, dynamic> rij,
  List<DagboekNotitie> notities,
) {
  final nieuw = Map<String, dynamic>.from(rij);
  if (notities.isEmpty) {
    nieuw.remove('notities');
  } else {
    nieuw['notities'] = notitiesAlsTekst(notities);
  }
  return nieuw;
}
