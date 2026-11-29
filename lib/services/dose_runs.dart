import 'report_window.dart';

/// Eén dag uit het medicatieregime van een middel.
///
/// [regimenLabel] is de dosering zoals die op die dag gold, of
/// "800 / 1000" voor een dag binnen een afwisselende reeks.
/// [taken] geeft aan of er op die dag daadwerkelijk is ingenomen.
class DailyDoseRecord {
  final DateTime date;
  final String regimenLabel;
  final bool taken;

  const DailyDoseRecord({
    required this.date,
    required this.regimenLabel,
    required this.taken,
  });
}

/// Een aaneengesloten periode met hetzelfde regimen.
class DoseRun {
  final DateTime startDate;
  final DateTime endDate;
  final int totalDays;
  final int takenDays;
  final String regimenLabel;

  const DoseRun({
    required this.startDate,
    required this.endDate,
    required this.totalDays,
    required this.takenDays,
    required this.regimenLabel,
  });

  bool get isAlternating => regimenLabel.contains(' / ');
}

/// Voegt opeenvolgende dagen met exact hetzelfde [DailyDoseRecord.regimenLabel]
/// samen tot runs. Een gat in de datums of een andere dosering start een
/// nieuwe run. De uitvoer is oplopend op startdatum.
List<DoseRun> buildDoseRuns(List<DailyDoseRecord> records) {
  if (records.isEmpty) return const [];

  final gesorteerd = records.toList()
    ..sort((a, b) => _dag(a.date).compareTo(_dag(b.date)));

  final runs = <DoseRun>[];
  var start = _dag(gesorteerd.first.date);
  var vorigeDag = start;
  var label = gesorteerd.first.regimenLabel;
  var totaal = 1;
  var genomen = gesorteerd.first.taken ? 1 : 0;

  void sluitAf() {
    runs.add(DoseRun(
      startDate: start,
      endDate: vorigeDag,
      totalDays: totaal,
      takenDays: genomen,
      regimenLabel: label,
    ));
  }

  for (var i = 1; i < gesorteerd.length; i++) {
    final record = gesorteerd[i];
    final dag = _dag(record.date);
    final aansluitend = dag.difference(vorigeDag).inDays == 1;
    if (aansluitend && record.regimenLabel == label) {
      totaal++;
      if (record.taken) genomen++;
      vorigeDag = dag;
      continue;
    }
    sluitAf();
    start = dag;
    vorigeDag = dag;
    label = record.regimenLabel;
    totaal = 1;
    genomen = record.taken ? 1 : 0;
  }
  sluitAf();
  return runs;
}

DateTime _dag(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// Bouwt dagrecords voor een medicatiegroep en herkent afwisselende reeksen
/// (minimaal vier dagen, exact twee doseringen). Binnen zo'n reeks krijgen
/// alle dagen het label "A / B", zodat [buildDoseRuns] de reeks als één run
/// teruggeeft.
List<DailyDoseRecord> buildDailyDoseRecords({
  required Map<String, String> doseByDate,
  required ReportWindow window,
}) {
  final datums = doseByDate.keys.toList()..sort();
  final dagen = <DateTime>[];
  final doses = <String>[];
  for (final iso in datums) {
    final d = DateTime.tryParse(iso);
    if (d == null) continue;
    final dag = DateTime.utc(d.year, d.month, d.day);
    // Alleen dagen binnen de rapportperiode.
    if (dag.isBefore(window.startDateUtc) || dag.isAfter(window.endDateUtc)) {
      continue;
    }
    dagen.add(dag);
    doses.add(doseByDate[iso]!);
  }

  final labels = List<String>.from(doses);
  var i = 0;
  while (i + 3 < dagen.length) {
    // De laatste dag van een constant blok is geen start van een wisselreeks,
    // ook al wijkt de volgende dag af.
    if (i > 0 &&
        dagen[i].difference(dagen[i - 1]).inDays == 1 &&
        doses[i] == doses[i - 1]) {
      i++;
      continue;
    }
    // Zoek een aansluitende, strikt alternerende reeks vanaf i.
    var j = i + 1;
    if (doses[j] == doses[i]) {
      i++;
      continue;
    }
    while (j + 1 < dagen.length &&
        dagen[j + 1].difference(dagen[j]).inDays == 1 &&
        doses[j + 1] != doses[j] &&
        doses[j + 1] == doses[j - 1]) {
      // Als de volgende dag de start van een nieuw constant blok is, stopt
      // de wisselreeks vóór die dag.
      if (j + 2 < dagen.length &&
          dagen[j + 2].difference(dagen[j + 1]).inDays == 1 &&
          doses[j + 2] == doses[j + 1]) {
        break;
      }
      j++;
    }
    if (j - i + 1 >= 4) {
      final label = '${doses[i]} / ${doses[i + 1]}';
      for (var k = i; k <= j; k++) {
        labels[k] = label;
      }
      i = j + 1;
    } else {
      i++;
    }
  }

  return [
    for (var k = 0; k < dagen.length; k++)
      DailyDoseRecord(
        date: dagen[k],
        regimenLabel: labels[k],
        taken: true,
      ),
  ];
}
