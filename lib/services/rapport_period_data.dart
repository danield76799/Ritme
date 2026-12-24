part of 'rapport_generator.dart';

/// Alle databasegegevens die de rapport-secties gebruiken, plus de
///elperlogica om de periode consistent te hanteren.
class _PeriodData {
  final DateTime startDate;
  final DateTime endDate;
  final List<Map<String, dynamic>> dailyLogs;
  final List<Map<String, dynamic>> medicationConfigs;
  final Map<int, List<Map<String, dynamic>>> schedulesByMed;
  final Map<String, List<Map<String, dynamic>>> intakesByDate;

  _PeriodData({
    required this.startDate,
    required this.endDate,
    required this.dailyLogs,
    required this.medicationConfigs,
    required this.schedulesByMed,
    required this.intakesByDate,
  });

  /// Aantal kalenderdagen in de periode (start- en einddag tellen mee).
  int get days => DateTime.utc(endDate.year, endDate.month, endDate.day)
          .difference(DateTime.utc(startDate.year, startDate.month, startDate.day))
          .inDays +
      1;

  /// Alle dagen van de periode, oplopend. Ook hier via de DateTime-
  /// constructor, zodat de zomertijd-overgang de klok niet verzet.
  List<DateTime> get allDays => List<DateTime>.generate(
        days,
        (i) => DateTime(startDate.year, startDate.month, startDate.day + i),
      );

  List<Map<String, dynamic>> schedulesFor(int medId) =>
      schedulesByMed[medId] ?? const [];

  /// Staat er op [day] een dosis gepland voor dit schema?
  bool isScheduledOn(Map<String, dynamic> sched, DateTime day) {
    final days = (sched['days_of_week']?.toString() ?? '1,2,3,4,5,6,7')
        .split(',')
        .map(int.tryParse)
        .whereType<int>();
    return days.contains(day.weekday);
  }

  /// Hoe vaak is [medId] op [dateStr] ingenomen? (0 = niet ingenomen)
  int takenOn(int medId, String dateStr) {
    final rows = intakesByDate[dateStr] ?? const [];
    for (final r in rows) {
      if (_asInt(r['medication_id']) != medId) continue;
      final v = r['aantal_ingenomen'];
      if (v is int) return v;
      if (v is String) return int.tryParse(v) ?? 0;
    }
    return 0;
  }

  /// Is dit middel actief (niet gestopt/verwijderd)?
  /// Uitgeschakelde middelen (deleted-vlag of een stopped_at in het verleden)
  /// horen niet thuis in het rapport als "actief schema" of in de
  /// therapietrouw-berekening: hun doses waren immers gestopt.
  static bool isActiveMedication(Map<String, dynamic> med) {
    final del = med['deleted'];
    if (del == 1 || del == '1' || del == true) return false;
    final stopped = med['stopped_at']?.toString();
    if (stopped != null && stopped.isNotEmpty) {
      final d = DateTime.tryParse(stopped);
      if (d != null && !d.isAfter(DateTime.now())) return false;
    }
    return true;
  }

  /// Sleutel voor ontdubbeling: naam + dosis + eenheid + vast/PRN + tijden.
  /// Twee precies dezelfde invoeren (bijv. na een verwijder-/herinvoer-cyclus)
  /// leveren zo één regel op in het rapport.
  String dedupKey(Map<String, dynamic> med) {
    final id = _asInt(med['id']);
    final name = (med['naam'] ?? '').toString().trim().toLowerCase();
    final dosis = (med['dosering'] ?? '').toString().trim().toLowerCase();
    final eenheid = (med['eenheid'] ?? '').toString().trim().toLowerCase();
    final times = schedulesFor(id)
        .map((s) => (s['reminder_time'] ?? '').toString())
        .toList()
      ..sort();
    final soort = times.isEmpty ? 'prn' : 'vast';
    return '$name|$dosis|$eenheid|$soort|${times.join(',')}';
  }

  /// Actieve medicatie, ontdubbeld op [dedupKey].
  List<Map<String, dynamic>> get activeMedications {
    final seen = <String>{};
    final result = <Map<String, dynamic>>[];
    for (final med in medicationConfigs) {
      if (!isActiveMedication(med)) continue;
      if (seen.add(dedupKey(med))) result.add(med);
    }
    return result;
  }

  /// Groepssleutel voor hetzelfde middel over config-varianten heen
  /// (naam + dosis + eenheid, genormaliseerd). Eén middel kan meerdere
  /// configs hebben — bijv. een gestopte en later opnieuw aangemaakte —
  /// en de inname-historie kan over beide verdeeld zijn.
  static String medGroupKey(Map<String, dynamic> med) {
    final name = (med['naam'] ?? '').toString().trim().toLowerCase();
    final dosis =
        (med['dosering'] ?? '').toString().trim().toLowerCase().replaceAll(',', '.');
    final eenheid = (med['eenheid'] ?? '').toString().trim().toLowerCase();
    return '$name|$dosis|$eenheid';
  }

  Map<String, List<int>>? _groupIdsCache;

  /// Alle config-ids van hetzelfde middel (incl. gestopte varianten).
  List<int> mergedIds(int id) {
    _groupIdsCache ??= () {
      final map = <String, List<int>>{};
      for (final med in medicationConfigs) {
        map.putIfAbsent(medGroupKey(med), () => []).add(_asInt(med['id']));
      }
      return map;
    }();
    for (final entry in _groupIdsCache!.entries) {
      if (entry.value.contains(id)) return entry.value;
    }
    return [id];
  }

  /// Innames op [dateStr], onafhankelijk van aan welke config-variant ze
  /// hangen. Telt als 'ingenomen' zodra minimaal één variant een inname meldt.
  int takenOnMerged(int medId, String dateStr) {
    final rows = intakesByDate[dateStr] ?? const [];
    final ids = mergedIds(medId).toSet();
    for (final r in rows) {
      if (!ids.contains(_asInt(r['medication_id']))) continue;
      final v = r['aantal_ingenomen'];
      final n = v is int ? v : int.tryParse('$v') ?? 0;
      if (n > 0) return n;
    }
    return 0;
  }

  /// Alle config-groepen (zelfde middel), inclusief gestopte varianten.
  List<List<Map<String, dynamic>>> get medicationGroups {
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final med in medicationConfigs) {
      groups.putIfAbsent(medGroupKey(med), () => []).add(med);
    }
    return groups.values.toList();
  }

  /// Eerste dag zonder inname (stopdatum), of null als het middel loopt.
  DateTime? stopDateOf(Map<String, dynamic> med) {
    final raw = med['stopped_at']?.toString();
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  bool _isDeleted(Map<String, dynamic> med) {
    final del = med['deleted'];
    return del == 1 || del == '1' || del == true;
  }

  /// Dosis-tijdstippen die op [day] voor deze groep gelden. Een gestopte
  /// config telt t/m de dag vóór de stopdatum; oudere stops zonder datum
  /// (legacy) tellen niet mee.
  List<String> doseTimesOn(List<Map<String, dynamic>> group, DateTime day) {
    final times = <String>{};
    for (final med in group) {
      final stop = stopDateOf(med);
      if (stop != null && !day.isBefore(stop)) continue;
      if (stop == null && _isDeleted(med)) continue;
      for (final sched in schedulesFor(_asInt(med['id']))) {
        if (!isScheduledOn(sched, day)) continue;
        final t = (sched['reminder_time'] ?? '').toString();
        if (t.isNotEmpty) times.add(t);
      }
    }
    return times.toList()..sort();
  }

  /// De dagelijkse stemming van [day], of null als die niet is vastgelegd.
  ///
  /// Dit is de ENIGE stemmingsbron voor alle rapport-secties (ook Slaap vs
  /// Stemming): `daily_logs.stemming_hoog`, gekoppeld op `yyyy-MM-dd`.
  /// Waarden buiten −5..+5 zijn geen stemming — oude ochtend-check-ins
  /// schreven daar P-score×2 (2..10) in — en gelden als ontbrekend.
  double? moodOn(DateTime day) {
    final log = dailyLogs
        .where((l) => l['date'] == _dateStr(day))
        .firstOrNull;
    if (log == null) return null;
    final v = _extractDouble(log['stemming_hoog']);
    if (v == null || v < -5 || v > 5) return null;
    return v;
  }

  /// Slaapduur van [day], of null. Alleen positieve waarden gelden als
  /// geldige slaap (0 of negatief = niet ingevuld), net als in de samenvatting.
  double? sleepOn(DateTime day) {
    final log = dailyLogs
        .where((l) => l['date'] == _dateStr(day))
        .firstOrNull;
    if (log == null) return null;
    final uren = _extractDouble(log['sleep_hours']) ??
        _extractDouble(log['uren_slaap']);
    if (uren == null || uren <= 0) return null;
    return uren;
  }
}

/// Eén medicatiegebeurtenis in de weekcontext.
class _MedEvent {
  _MedEvent.change(this.datum, this.naam, this.dosis, this.eenheid)
      : stop = false;
  _MedEvent.stop(this.datum, this.naam)
      : dosis = '',
        eenheid = '',
        stop = true;

  final DateTime datum;
  final String naam;
  final String dosis;
  final String eenheid;
  final bool stop;
}

class _WeeklyTotals {
  double totalMood = 0;
  int moodCount = 0;
  double? moodMin;
  double? moodMax;
  double totalSleep = 0;
  int sleepCount = 0;
  double? sleepMin;
  double? sleepMax;
  double totalPScore = 0;
  int pScoreDays = 0;
  double? pMin;
  double? pMax;
  int takenCount = 0;
  int intakeCount = 0;

  /// Dagen met enige gebruikersinvoer (stemming, slaap of gelogd anker).
  int activeDays = 0;
  int calendarDays = 0;

  /// Staan er vandaag nog geplande doses open (tijdstip nog niet verstreken)?
  bool todayHasOpenDoses = false;

  /// Zijn er in de periode überhaupt doses ingepland (ook zonder dat er al
  /// een aan de beurt was)? Dan tonen we 0/0 i.p.v. de regel weg te laten.
  bool hasScheduledDoses = false;

  /// Aantal afgeronde dagen (de lopende dag telt niet mee).
  int completedDays = 0;
  int activeCompletedDays = 0;

  /// Heeft de lopende dag al invoer, terwijl hij buiten de telling valt?
  bool todayHasEntries = false;

  /// Doses van vandaag die op het generatiemoment nog niet verstreken zijn.
  int upcomingToday = 0;

  /// Laatste 7 afgeronde dagen van de periode (kolom 'Laatste 7 dagen').
  double l7MoodSum = 0;
  int l7MoodN = 0;
  double l7SleepSum = 0;
  int l7SleepN = 0;
  double l7PSum = 0;
  int l7PN = 0;
  int l7Taken = 0;
  int l7Intake = 0;

  /// Aantal afgeronde dagen met een P-Score ≥ 3.5 (het SRT-doel).
  int pGoalDays = 0;
}

