import '../service_locator.dart';
import 'dose_runs.dart';
import 'report_window.dart';
import 'rapport_strings.dart';
import '../utils/dagboek_notities.dart';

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

/// Generates comprehensive reports for bipolar disorder management
/// Life Chart Method (LCM) style for healthcare providers
class RapportGenerator {
  static final RapportGenerator instance = RapportGenerator._();
  RapportGenerator._();

  /// Weergavenaam van een middel: trailing spaces weg en de eerste letter
  /// automatisch een hoofdletter. Zonder dit levert gebruikersinvoer
  /// ("Lurasidon ", "lithium ") kapotte Markdown en inconsistente
  /// hoofdletters op.
  static String formatMedName(String rawName) {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty) return '';
    return '${trimmed[0].toUpperCase()}${trimmed.substring(1)}';
  }

  /// Start van de rapportperiode: exact [days] kalenderdagen, met de
  /// einddag als laatste dag. `days - 1` omdat zowel de eerste als de
  /// laatste dag meetellen — 14 dagen betekent 13 dagen terug, niet 14.
  ///
  /// De verschuiving gaat bewust via de DateTime-constructor en niet via
  /// `Duration(days: ...)`: over de zomertijd-overgang heen duurt een dag
  /// 23 of 25 uur, waardoor `subtract` de klok een uur verzet en de
  /// datumdatum `01:00` in plaats van `00:00` wordt.
  static DateTime periodStart(DateTime end, int days) {
    return DateTime(end.year, end.month, end.day - (days - 1));
  }

  /// De weken van de periode, nieuwste week eerst. Elke week loopt van
  /// maandag tot zondag en wordt afgeknipt op de periodegrenzen, zodat het
  /// weekoverzicht exact dezelfde dagen bestrijkt als de header.
  static List<List<DateTime>> periodWeeks(DateTime start, DateTime end) {
    final days = end.difference(start).inDays + 1;
    final weeks = <List<DateTime>>[];
    for (int w = 0; w * 7 < days; w++) {
      final weekEnd = DateTime(end.year, end.month, end.day - (7 * w));
      final weekStart =
          DateTime(weekEnd.year, weekEnd.month, weekEnd.day - 6);
      final from = weekStart.isBefore(start) ? start : weekStart;
      final to = weekEnd.isAfter(end) ? end : weekEnd;
      final week = <DateTime>[];
      for (int i = 6; i >= 0; i--) {
        final d = DateTime(weekEnd.year, weekEnd.month, weekEnd.day - i);
        if (d.isBefore(from) || d.isAfter(to)) continue;
        week.add(d);
      }
      if (week.isNotEmpty) weeks.add(week);
    }
    return weeks;
  }

  /// Generate a full Life Chart Method (LCM) report as markdown
  /// Bouwt het LCM-rapport.
  ///
  /// [now], [startDate] en [endDate] zijn optioneel en alleen bedoeld voor
  /// tests: standaard worden de werkelijke datum en een periode van [days]
  /// dagen gebruikt.
  Future<String> generateLCMReport({
    int days = 30,
    String? localeCode,
    DateTime? now,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final s = localeCode != null
        ? RapportStrings.withLocale(localeCode)
        : RapportStrings();
    final generatedAt = now ?? DateTime.now();
    final eind = endDate ??
        DateTime(generatedAt.year, generatedAt.month, generatedAt.day);
    final start = startDate ?? periodStart(eind, days);
    final window = ReportWindow(
      startDate: start,
      endDate: eind,
      generatedAt: generatedAt,
    );
    final periodeDagen = window.totalCalendarDays;
    final startStr = _dateStr(start);
    final endStr = _dateStr(eind);

    final buf = StringBuffer();
    await _buildHeader(buf, s, start, eind, generatedAt, window: window);

    final period = await _loadPeriodData(start, eind);
    final peilDatum =
        window.hasOngoingDay ? DateTime(generatedAt.year, generatedAt.month, generatedAt.day) : null;

    final srmRange = await db.getSrmActivitiesRange(startStr, endStr);
    final srmByDate = <String, List<Map<String, dynamic>>>{};
    for (final a in srmRange) {
      final d = a['date']?.toString() ?? '';
      srmByDate.putIfAbsent(d, () => []).add(a);
    }
    final pScores = _dailyPScores(srmByDate);
    final totals = _computeTotals(
      period,
      pScores,
      generatedAt,
      window,
    );
    _buildSummary(buf, s, totals);                     // 2. Samenvatting
    await _buildWeeklyOverview(buf, s, period, pScores, generatedAt, window: window, totDatum: peilDatum); // 3. Weekoverzicht
    await _buildMedicationSection(buf, s, period, generatedAt, window); // 4. Medicatie
    await _buildMedicationSchema(buf, s, period);      // 5. Mediciatieschema
    await _buildDagboek(buf, s, startStr, endStr, period, pScores); // 6. Dagboek
    _buildCorrelation(buf, s, period, pScores, generatedAt, window: window, totDatum: peilDatum); // 7. Correlaties
    await _buildMoodCheck(buf, s, startStr, endStr);   // 8. Stemmingscheck (alleen bij data)
    await _buildEpisodes(buf, s, period);
    await _buildProdromalWarnings(buf, s, periodeDagen);
    await _buildCrisisPlan(buf, s);

    buf.writeln('---');
    buf.writeln(s.footer);

    return buf.toString();
  }

  // === HEADER ===

  Future<void> _buildHeader(
    StringBuffer buf,
    RapportStrings s,
    DateTime startDate,
    DateTime endDate,
    DateTime now, {
    required ReportWindow window,
  }) async {
    buf.writeln(s.lifeChartTitle);
    buf.writeln();
    buf.writeln(s.disclaimer);
    buf.writeln();
    final dagenLabel = window.totalCalendarDays == 0
        ? ''
        : window.hasOngoingDay
            ? ' (${s.afgerondeDagenMetLopende(window.completedDays, window.totalCalendarDays)})'
            : ' (${s.afgerondeDagen(window.completedDays)})';
    buf.writeln(
        '${s.period} ${_formatNL(startDate)} ${s.to} ${_formatNL(endDate)}$dagenLabel'
        ' · ${s.generated} ${_formatNL(now)} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}');
    // Settings
    final settings = await db.getSettings();
    if (settings != null && settings['username'] != null) {
      buf.writeln('${s.patientLabel}: ${settings['username']}');
    }
    buf.writeln();
    // Legenda direct onder de metadata, vóór de eerste tabel.
    buf.writeln(s.legendaLine);
    buf.writeln();
    buf.writeln('---');
    buf.writeln();
  }

  // === 1. STEMMINGSCHECK (5 VAGEN) — COMPACTE SECTIE ===

  Future<void> _buildMoodCheck(
    StringBuffer buf,
    RapportStrings s,
    String startStr,
    String endStr,
  ) async {
    final assessments = await db.getMoodAssessmentRange(startStr, endStr);
    if (assessments.isEmpty) return;

    // Gemiddelden per vraag
    double sumQ1 = 0, sumQ3 = 0, sumQ4 = 0, sumQ5 = 0;
    double sumRaw = 0;
    int nQ1 = 0, nQ3 = 0, nQ4 = 0, nQ5 = 0, nRaw = 0;
    double? minQ1, maxQ1, minQ3, maxQ3, minQ4, maxQ4, minQ5, maxQ5;
    double? minRaw, maxRaw;
    final flagCounts = <String, int>{};
    for (final a in assessments) {
      final v1 = _extractDouble(a['q1_stemming']);
      final v3 = _extractDouble(a['q3_energie_detail']);
      final v4 = _extractDouble(a['q4_slaapbehoefte']);
      final v5 = _extractDouble(a['q5_gebeurtenis']);
      final raw =
          _extractDouble(a['gewogen_score']) ?? _extractDouble(a['berekende_score']);
      if (v1 != null) {
        sumQ1 += v1;
        nQ1++;
        if (minQ1 == null || v1 < minQ1) minQ1 = v1;
        if (maxQ1 == null || v1 > maxQ1) maxQ1 = v1;
      }
      if (v3 != null) {
        sumQ3 += v3;
        nQ3++;
        if (minQ3 == null || v3 < minQ3) minQ3 = v3;
        if (maxQ3 == null || v3 > maxQ3) maxQ3 = v3;
      }
      if (v4 != null) {
        sumQ4 += v4;
        nQ4++;
        if (minQ4 == null || v4 < minQ4) minQ4 = v4;
        if (maxQ4 == null || v4 > maxQ4) maxQ4 = v4;
      }
      if (v5 != null) {
        sumQ5 += v5;
        nQ5++;
        if (minQ5 == null || v5 < minQ5) minQ5 = v5;
        if (maxQ5 == null || v5 > maxQ5) maxQ5 = v5;
      }
      if (raw != null) {
        sumRaw += raw;
        nRaw++;
        if (minRaw == null || raw < minRaw) minRaw = raw;
        if (maxRaw == null || raw > maxRaw) maxRaw = raw;
      }
      final flags = (a['flags_json'] as String?) ?? '';
      if (flags.isNotEmpty) {
        for (final f in flags.split(',')) {
          if (f.trim().isEmpty) continue;
          flagCounts[f] = (flagCounts[f] ?? 0) + 1;
        }
      }
    }

    buf.writeln('## ${s.moodCheckTitle} — $nQ1 ${s.intakeMoments(nQ1)}');
    buf.writeln();
    buf.writeln('| ${s.metric} | ${s.average} | ${s.bandwidth} |');
    buf.writeln('|---------|-----------|-------------------------|');
    // Bipolaire schalen rond 0: consequent met +-teken (fmtMood).
    String bandbreedte(double? min, double? max) => (min == null || max == null)
        ? '–'
        : '${RapportStrings.fmtMood(min)} – ${RapportStrings.fmtMood(max)}';
    if (nQ1 > 0) {
      buf.writeln(
          '| **${s.mood}** (−4 ${s.to} +4) | ${RapportStrings.fmtMood(sumQ1 / nQ1)} | ${bandbreedte(minQ1, maxQ1)} |');
    }
    if (nQ3 > 0) {
      buf.writeln(
          '| **${s.energyLevel}** (−3 ${s.to} +3) | ${RapportStrings.fmtMood(sumQ3 / nQ3)} | ${bandbreedte(minQ3, maxQ3)} |');
    }
    if (nQ4 > 0) {
      buf.writeln(
          '| **${s.sleepNeed}** (${s.sleepNeedAnchor}) | ${RapportStrings.fmtMood(sumQ4 / nQ4)} | ${bandbreedte(minQ4, maxQ4)} |');
    }
    if (nQ5 > 0) {
      buf.writeln(
          '| **${s.importantEvent}** (${s.eventAnchor}) | ${RapportStrings.fmtMood(sumQ5 / nQ5)} | ${bandbreedte(minQ5, maxQ5)} |');
    }
    if (nRaw > 0) {
      buf.writeln(
          '| **${s.calculatedMood}** (−5 ${s.to} +5) | ${RapportStrings.fmtMood(sumRaw / nRaw)} | ${bandbreedte(minRaw, maxRaw)} |');
    }
    buf.writeln();

    // Bipolaire analyse-signalen (alleen als er signalen zijn)
    final signalLines = <String>[];
    for (final entry in flagCounts.entries) {
      final label = s.flagLabel(entry.key);
      if (label == null) continue;
      final pct = (entry.value * 100 / assessments.length).round();
      signalLines.add('- **$label**: ${entry.value}× ($pct%)');
    }
    if (signalLines.isNotEmpty) {
      buf.writeln('**${s.analysisSignalsTitle}:**');
      buf.writeln();
      buf.writeln(signalLines.join('\n'));
      buf.writeln();
    }
    // Losstaande meting: de 5-vragen stemmingcheck is een apart
    // instrument van de dagelijkse stemming die in het
    // weekoverzicht staat — de twee zijn niet rechtstreeks
    // vergelijkbaar.
    buf.writeln(s.moodCheckNote);
    buf.writeln();
  }

  /// Is deze dosis op [date] om [scheduledTime] ("HH:mm") al aan de beurt
  /// ten opzichte van [now]?
  /// - vorige dagen: altijd true
  /// - toekomstige dagen: altijd false
  /// - vandaag: alleen als het tijdstip is verstreken
  static bool isDoseDue({
    required DateTime date,
    required String? scheduledTime,
    required DateTime now,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    if (target.isBefore(today)) return true;
    if (target.isAfter(today)) return false;
    final parts = (scheduledTime ?? '').split(':');
    final hour = parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 23) : 23;
    final minute = parts.length > 1 ? (int.tryParse(parts[1]) ?? 59) : 59;
    final due = DateTime(date.year, date.month, date.day, hour, minute);
    return now.isAfter(due);
  }

  ({int expected, int taken}) _countGroupDoses(
    _PeriodData period,
    DateTime day,
    List<Map<String, dynamic>> group,
    DateTime now,
  ) {
    final anyId = _asInt(group.first['id']);
    final takenToday = period.takenOnMerged(anyId, _dateStr(day)) > 0;
    final times = period.doseTimesOn(group, day);
    var expected = 0, taken = 0;
    for (final t in times) {
      if (takenToday) {
        expected++;
        taken++;
      } else if (isDoseDue(date: day, scheduledTime: t, now: now)) {
        expected++;
      }
    }
    return (expected: expected, taken: taken);
  }

  // === PERIOEDATA ===

  Future<_PeriodData> _loadPeriodData(
    DateTime startDate,
    DateTime endDate,
  ) async {
    final startStr = _dateStr(startDate);
    final endStr = _dateStr(endDate);

    final dailyLogs = await db.getDailyLogs();
    final medicationConfigs = await db.getMedicationConfigsAll();
    final medicationSchedules = await db.getMedicationSchedules();
    final intakeRange = await db.getMedicationIntakeRange(startStr, endStr);

    // Per dag een map medicatie_id -> intake-rijen, voor een kalender-gebaseerde
    // adherence-berekening (ook niet-gelogde dagen tellen mee).
    final intakesByDate = <String, List<Map<String, dynamic>>>{};
    for (final r in intakeRange) {
      final d = r['date']?.toString() ?? '';
      intakesByDate.putIfAbsent(d, () => []).add(r);
    }

    final schedulesByMed = <int, List<Map<String, dynamic>>>{};
    for (final med in medicationConfigs) {
      final id = _asInt(med['id']);
      schedulesByMed[id] = medicationSchedules
          .where((s) => _asInt(s['medication_id']) == id)
          .toList();
    }

    return _PeriodData(
      startDate: startDate,
      endDate: endDate,
      dailyLogs: dailyLogs,
      medicationConfigs: medicationConfigs,
      schedulesByMed: schedulesByMed,
      intakesByDate: intakesByDate,
    );
  }

  /// P-scores per dag (gemiddelde van de P-scores van die dag).
  /// Muteert niets; bedoeld voor aggregatie.
  /// Alleen ankers die daadwerkelijk zijn vastgelegd tellen mee: een
  /// P-score zonder `actual_time` is een gepland/leeg anker en vertegen-
  /// woordigt geen waargenomen dag. De huidige dag telt dus alleen mee als
  /// er vandaag al een anker is gelogd.
  Map<String, double> _dailyPScores(Map<String, List<Map<String, dynamic>>> srmByDate) {
    final result = <String, double>{};
    srmByDate.forEach((date, acts) {
      double sum = 0;
      int n = 0;
      for (final a in acts) {
        final ps = a['p_score'];
        if (ps == null) continue;
        final tijd = (a['actual_time'] ?? '').toString().trim();
        if (tijd.isEmpty) continue; // niet gelogd anker
        sum += ps is int ? ps.toDouble() : double.tryParse('$ps') ?? 0;
        n++;
      }
      if (n > 0) result[date] = sum / n;
    });
    return result;
  }

  /// Aggregeert de totaalcijfers voor de samenvattingstabel. Aparte pass
  /// zodat de samenvatting bovenaan het rapport kan staan.
  _WeeklyTotals _computeTotals(
    _PeriodData period,
    Map<String, double> pScores,
    DateTime generatedAt,
    ReportWindow window,
  ) {
    final totals = _WeeklyTotals();
    totals.calendarDays = window.totalCalendarDays;
    totals.completedDays = window.completedDays;
    final vandaagUtc =
        DateTime.utc(generatedAt.year, generatedAt.month, generatedAt.day);

    // Laatste 7 afgeronde dagen van de periode: dezelfde 'afgerond'-regel als
    // de rest van de samenvatting (de lopende dag telt nergens mee).
    final afgerondeDagen = <DateTime>[];
    for (final d in period.allDays) {
      final isVandaag =
          DateTime.utc(d.year, d.month, d.day).isAtSameMomentAs(vandaagUtc);
      if (isVandaag && window.hasOngoingDay) continue;
      afgerondeDagen.add(DateTime.utc(d.year, d.month, d.day));
    }
    final laatste7 = (afgerondeDagen.length <= 7
            ? afgerondeDagen
            : afgerondeDagen.sublist(afgerondeDagen.length - 7))
        .toSet();

    for (final d in period.allDays) {
      final dateStr = _dateStr(d);
      final dagUtc = DateTime.utc(d.year, d.month, d.day);
      final isVandaag = dagUtc.isAtSameMomentAs(vandaagUtc);
      final inLast7 = laatste7.contains(dagUtc);

      final mood = period.moodOn(d);
      final sleep = period.sleepOn(d);
      final pScore = pScores[dateStr];

      // Medicatiedoses tellen wel voor de lopende dag: een dose van vandaag
      // is verstreken zodra het tijdstip voorbij is (of al ingenomen).
      for (final group in period.medicationGroups) {
        final tijden = period.doseTimesOn(group, d);
        if (tijden.isNotEmpty) totals.hasScheduledDoses = true;
        final dose = _countGroupDoses(period, d, group, generatedAt);
        totals.intakeCount += dose.expected;
        totals.takenCount += dose.taken;
        if (inLast7) {
          totals.l7Intake += dose.expected;
          totals.l7Taken += dose.taken;
        }
      }

      // De lopende dag is nog niet afgerond: hij telt niet mee in de
      // gemiddelden en in 'Dagen met data', maar wordt wel gemeld als
      // er al invoer is.
      if (isVandaag && window.hasOngoingDay) {
        if (mood != null || sleep != null || pScore != null) {
          totals.todayHasEntries = true;
        }
        continue;
      }

      if (mood != null) {
        totals.totalMood += mood;
        totals.moodCount++;
        if (totals.moodMin == null || mood < totals.moodMin!) totals.moodMin = mood;
        if (totals.moodMax == null || mood > totals.moodMax!) totals.moodMax = mood;
        if (inLast7) {
          totals.l7MoodSum += mood;
          totals.l7MoodN++;
        }
      }
      if (sleep != null) {
        totals.totalSleep += sleep;
        totals.sleepCount++;
        if (totals.sleepMin == null || sleep < totals.sleepMin!) {
          totals.sleepMin = sleep;
        }
        if (totals.sleepMax == null || sleep > totals.sleepMax!) {
          totals.sleepMax = sleep;
        }
        if (inLast7) {
          totals.l7SleepSum += sleep;
          totals.l7SleepN++;
        }
      }
      if (pScore != null) {
        totals.totalPScore += pScore;
        totals.pScoreDays++;
        if (totals.pMin == null || pScore < totals.pMin!) totals.pMin = pScore;
        if (totals.pMax == null || pScore > totals.pMax!) totals.pMax = pScore;
        if (pScore >= 3.5) totals.pGoalDays++;
        if (inLast7) {
          totals.l7PSum += pScore;
          totals.l7PN++;
        }
      }
      // Actieve dag: enige invoer (stemming, slaap of gelogd anker).
      if (mood != null || sleep != null || pScore != null) {
        totals.activeDays++;
        totals.activeCompletedDays++;
      }
    }

    // Doses van vandaag die nog moeten komen: niet meegeteld als verstreken.
    // Alleen zinvol als de periode op de lopende dag eindigt.
    if (window.hasOngoingDay)
      for (final group in period.medicationGroups) {
      final tijden = period.doseTimesOn(group, DateTime(generatedAt.year,
          generatedAt.month, generatedAt.day));
      final anyId = _asInt(group.first['id']);
      final takenToday =
          period.takenOnMerged(anyId, _dateStr(DateTime(generatedAt.year,
                  generatedAt.month, generatedAt.day))) >
              0;
      for (final t in tijden) {
        if (takenToday) continue;
        final parts = t.split(':');
        final uur = int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 23;
        final minuut =
            int.tryParse(parts.length > 1 ? parts[1] : '') ?? 59;
        final scheduledAt = DateTime(
          generatedAt.year,
          generatedAt.month,
          generatedAt.day,
          uur,
          minuut,
        );
        if (!window.isDoseElapsed(scheduledAt)) totals.upcomingToday++;
      }
    }
    return totals;
  }

  // === 2. WEEKOVERZICHT ===

  Future<void> _buildWeeklyOverview(
    StringBuffer buf,
    RapportStrings s,
    _PeriodData period,
    Map<String, double> pScores,
    DateTime now, {
    DateTime? totDatum,
    required ReportWindow window,
  }) async {
    // Dagboek-entries per dag, voor de "Notities / Ankers"-kolom
    final dagboek = await db.getDagboekRange(
      _dateStr(period.startDate),
      _dateStr(period.endDate),
    );
    final dagboekByDate = <String, List<Map<String, dynamic>>>{};
    for (final e in dagboek) {
      final d = e['date']?.toString() ?? '';
      if (d.isEmpty) continue;
      dagboekByDate.putIfAbsent(d, () => []).add(e);
    }

    buf.writeln('## ${s.weeklyOverview}');
    buf.writeln();
    buf.writeln(
        '| ${s.week} | ${s.weekMoodColumn} | ${s.weekSleepColumn} | ${s.weekPColumn} | ${s.weekMedsColumn} | ${s.journalAlertsColumn} | ${s.medChangesColumn} |');
    buf.writeln('|------|--------------|-----------|-------------|-----------|---------------|----------------------|');

    // Gebeurtenissen in het medicatieverloop (dosiswijziging of stop) die
    // als context in de weekrij horen.
    final medEvents = _medicationEvents(period, window);

    // Loop per week (nieuwste week eerst). De weken bestrijken exact de
    // rapportperiode: dezelfde grenzen als de header en de samenvatting.
    for (final week in periodWeeks(period.startDate, period.endDate)) {
      double wMood = 0;
      int wMoodN = 0;
      double? wMoodMin;
      double? wMoodMax;
      double wSleep = 0;
      int wSleepN = 0;
      double? wSleepMin;
      double? wSleepMax;
      double wP = 0;
      int wPN = 0;
      int wTaken = 0;
      int wIntake = 0;

      for (final d in week) {
        if (totDatum != null && !d.isBefore(totDatum)) continue;
        final dateStr = _dateStr(d);

        final mood = period.moodOn(d);
        if (mood != null) {
          wMood += mood;
          wMoodN++;
          if (wMoodMin == null || mood < wMoodMin) wMoodMin = mood;
          if (wMoodMax == null || mood > wMoodMax) wMoodMax = mood;
        }
        final sleep = period.sleepOn(d);
        if (sleep != null) {
          wSleep += sleep;
          wSleepN++;
          if (wSleepMin == null || sleep < wSleepMin) wSleepMin = sleep;
          if (wSleepMax == null || sleep > wSleepMax) wSleepMax = sleep;
        }

        // Zelfde P-score-bron en -regels als de samenvatting.
        final pScore = pScores[dateStr];
        if (pScore != null) {
          wP += pScore;
          wPN++;
        }

        // Medicatie: verwachte doses (alleen verstreken óf al ingenomen).
        for (final group in period.medicationGroups) {
          final dose = _countGroupDoses(period, d, group, now);
          wIntake += dose.expected;
          wTaken += dose.taken;
        }
      }

      final weekStart = week.first;
      final weekEnd = week.last;
      // Onvolledige weken expliciet labelen: de lopende week (met het aantal
      // afgeronde dagen) en restdagen aan het begin/een afgeknipt einde.
      final bevatLopendeDag = window.hasOngoingDay &&
          week.any((d) =>
              d.year == now.year && d.month == now.month && d.day == now.day);
      final weekSuffix = week.length >= 7 && !bevatLopendeDag
          ? ''
          : s.weekLabelSuffix(
              lopend: bevatLopendeDag,
              dagen: bevatLopendeDag ? week.length - 1 : week.length,
            );
      final weekLabel =
          '${RapportStrings.fmtDatumKort(weekStart)} ${s.dateRangeJoiner} ${RapportStrings.fmtDatumKort(weekEnd)}$weekSuffix';
      final moodStr = wMoodN > 0
          ? '${RapportStrings.fmtMood(wMood / wMoodN)} '
              '(${RapportStrings.fmtMood(wMoodMin!)} / ${RapportStrings.fmtMood(wMoodMax!)})'
          : '-';
      final sleepStr = wSleepN > 0
          ? '${s.formatHours(wSleep / wSleepN)} '
              '(${s.formatHours(wSleepMin!)} – ${s.formatHours(wSleepMax!)})'
          : '-';
      final pStr = wPN > 0 ? RapportStrings.fmt1(wP / wPN) : '-';
      final medStr = wIntake > 0 ? '$wTaken/$wIntake' : '-';

      // Notities/ankers: aantal entries, gemiddelde score, en de dagen
      // met een lage score (<= 2) als expliciete ankerpunten.
      final anchorEntries = <Map<String, dynamic>>[];
      for (final d in week) {
        anchorEntries.addAll(dagboekByDate[_dateStr(d)] ?? const []);
      }
      String anchorStr = '–';
      if (anchorEntries.isNotEmpty) {
        double scoreSum = 0;
        int scoreN = 0;
        final lageDagen = <String>{};
        for (final e in anchorEntries) {
          final sc = _extractDouble(e['score']);
          if (sc != null) {
            scoreSum += sc;
            scoreN++;
            if (sc <= 2) {
              final dStr = e['date']?.toString() ?? '';
              if (dStr.length >= 10) {
                lageDagen.add(RapportStrings.fmtDatumKortStr(dStr));
              }
            }
          }
        }
        anchorStr = scoreN > 0
            ? '${s.notitieCount(anchorEntries.length)} (gem ${RapportStrings.fmt1(scoreSum / scoreN)})'
            : s.notitieCount(anchorEntries.length);
        if (lageDagen.isNotEmpty) {
          anchorStr += ' · ⚠ ${lageDagen.join(', ')}';
        }
      }
      final weekEvents = <_MedEvent>[];
      for (final d in week) {
        weekEvents.addAll(medEvents[_dateStr(d)] ?? const <_MedEvent>[]);
      }
      final medDelen = <String>[];
      if (weekEvents.isNotEmpty) {
        medDelen.add(_formatWeekEvents(weekEvents, s).replaceAll(' · ', '<br>'));
      }
      // PRN-gebruik hoort niet in de wijzigingen: compacte weektelling per
      // middel + dosering, zodat de behandelaar direct ziet hoe vaak het is
      // ingezet zonder ruis in de kolom.
      final prnRegel =
          _prnWeekSamenvatting(s, period, week, totDatum: totDatum);
      if (prnRegel != null) medDelen.add(prnRegel);
      final medChangesStr =
          medDelen.isEmpty ? '–' : medDelen.join('<br>');
      buf.writeln(
          '| $weekLabel | $moodStr | $sleepStr | $pStr | $medStr | $anchorStr | $medChangesStr |');
    }

    buf.writeln();
    buf.writeln('---');
    buf.writeln();
  }

  /// Soort-label voor gestopte/afgebouwde medicatie: PRN zonder schema,
  /// 'afbouw' bij meerdere doseringen, anders null (vast).
  String? _medSoortTag(
    _PeriodData period,
    List<Map<String, dynamic>> group,
    Map<String, Map<String, dynamic>> byDate,
  ) {
    final heeftSchema = group.any(
        (m) => period.schedulesFor(_asInt(m['id'])).isNotEmpty);
    if (!heeftSchema) return 'PRN';
    final doses = byDate.values
        .map((r) => (r['dosering']?.toString() ?? '').trim())
        .where((d) => d.isNotEmpty)
        .map(RapportStrings.fmtDose)
        .toSet();
    return doses.length > 1 ? 'afbouw' : null;
  }

  /// Label voor een gestopt middel: met laatste inname als die afwijkt van
  /// de officiële stopdatum.
  String? _gestoptLabel(
    _PeriodData period,
    List<Map<String, dynamic>> group,
    String? laatsteInnameIso,
  ) {
    DateTime? stop;
    for (final m in group) {
      final d = period.stopDateOf(m);
      if (d != null && (stop == null || d.isAfter(stop))) stop = d;
    }
    if (stop == null) return null;
    final stopStr = RapportStrings.fmtDatumKort(stop);
    final laatste = laatsteInnameIso == null
        ? null
        : DateTime.tryParse(laatsteInnameIso);
    if (laatste != null &&
        (laatste.year != stop.year ||
            laatste.month != stop.month ||
            laatste.day != stop.day)) {
      return 'laatste inname: ${RapportStrings.fmtDatumKort(laatste)}, '
          'gestopt: $stopStr';
    }
    return 'gestopt: $stopStr';
  }

  /// Compacte PRN-samenvatting voor één week: 'PRN: 5× Olanzapine (2.5 mg)'.
  /// Per middel + dosering geteld; leeg (null) als er niets is ingenomen.
  String? _prnWeekSamenvatting(
    RapportStrings s,
    _PeriodData period,
    List<DateTime> week, {
    DateTime? totDatum,
  }) {
    final prnIds = <int, ({String naam, String eenheid})>{};
    for (final group in period.medicationGroups) {
      final heeftSchema = group
          .any((m) => period.schedulesFor(_asInt(m['id'])).isNotEmpty);
      if (heeftSchema) continue;
      final naam = formatMedName((group
                  .firstWhere(_PeriodData.isActiveMedication,
                      orElse: () => group.first)['naam'] ??
              '')
          .toString());
      if (naam.isEmpty) continue;
      final eenheid = (group.first['eenheid']?.toString() ?? '').trim();
      for (final m in group) {
        prnIds[_asInt(m['id'])] = (naam: naam, eenheid: eenheid);
      }
    }
    if (prnIds.isEmpty) return null;

    final teller = <String, int>{};
    final labels = <String, String>{};
    for (final d in week) {
      if (totDatum != null && !d.isBefore(totDatum)) continue;
      for (final row in period.intakesByDate[_dateStr(d)] ?? const []) {
        final info = prnIds[_asInt(row['medication_id'])];
        if (info == null) continue;
        if (!_isTaken(row)) continue;
        final raw = (row['dosering']?.toString() ?? '').trim();
        final dosis = [
          RapportStrings.fmtDose(raw.isNotEmpty ? raw : ''),
          info.eenheid,
        ].where((x) => x.isNotEmpty).join(' ');
        final key = '${info.naam}|$dosis';
        labels[key] = dosis;
        final v = row['aantal_ingenomen'];
        final aantal = v is int ? v : int.tryParse('$v') ?? 1;
        teller[key] = (teller[key] ?? 0) + (aantal > 0 ? aantal : 1);
      }
    }
    if (teller.isEmpty) return null;
    final sleutels = teller.keys.toList()..sort();
    final delen = <String>[
      for (final k in sleutels)
        '${teller[k]}× ${k.split('|').first} (${labels[k]})',
    ];
    return '${s.prnTag}: ${delen.join(' · ')}';
  }

  /// Medicatiegebeurtenissen per dag: dosiswijzigingen (afgeleid uit de
  /// dosering die bij de inname is vastgelegd) en stopmomenten.
  Map<String, List<_MedEvent>> _medicationEvents(
    _PeriodData period,
    ReportWindow window,
  ) {
    final events = <String, List<_MedEvent>>{};
    final start = _dateStr(period.startDate);
    final eind = _dateStr(period.endDate);

    void voegToe(String datum, _MedEvent event) {
      if (datum.compareTo(start) < 0 || datum.compareTo(eind) > 0) return;
      events.putIfAbsent(datum, () => []).add(event);
    }

    for (final groep in period.medicationGroups) {
      final naam = formatMedName(
          (groep.firstWhere(_PeriodData.isActiveMedication,
                  orElse: () => groep.first)['naam'] ??
              '').toString());
      if (naam.isEmpty) continue;
      final eenheid = (groep.first['eenheid']?.toString() ?? '').trim();

      // Stopmoment.
      for (final m in groep) {
        final stop = period.stopDateOf(m);
        if (stop != null) {
          voegToe(_dateStr(stop), _MedEvent.stop(stop, naam));
        }
      }

      // Dosiswijzigingen: alleen vaste medicatie (met schema). PRN-innames
      // horen niet in de dag-op-dag dose-diff: een PRN-inname na een lege dag
      // (0 → X mg) is geen medicatiewijziging.
      final heeftSchema =
          groep.any((m) => period.schedulesFor(_asInt(m['id'])).isNotEmpty);
      if (!heeftSchema) continue;

      // Dezelfde runs als het medicatieverloop, op basis van innames die ook
      // echt genomen zijn.
      final perDag = <String, String>{};
      for (final entry in period.intakesByDate.entries) {
        for (final row in entry.value) {
          final id = _asInt(row['medication_id']);
          if (!groep.any((m) => _asInt(m['id']) == id)) continue;
          if (!_isTaken(row)) continue;
          final dosis = (row['dosering']?.toString() ?? '').trim();
          if (dosis.isEmpty) continue;
          perDag.putIfAbsent(entry.key, () => RapportStrings.fmtDose(dosis));
        }
      }
      final runs = buildDoseRuns(buildDailyDoseRecords(
        doseByDate: perDag,
        window: window,
      ));
      String? vorigeLabel;
      for (final run in runs) {
        // De baseline-dosering aan het begin van de rapportperiode is geen
        // wijziging.
        if (run.startDate.isAtSameMomentAs(window.startDateUtc)) {
          vorigeLabel = run.regimenLabel;
          continue;
        }
        // Een gat in de innames (gemiste dag) start een nieuwe run met
        // dezelfde dosering — dat is géén wijziging.
        if (run.regimenLabel == vorigeLabel) {
          vorigeLabel = run.regimenLabel;
          continue;
        }
        voegToe(
          _dateStr(run.startDate),
          _MedEvent.change(run.startDate, naam, run.regimenLabel, eenheid),
        );
        vorigeLabel = run.regimenLabel;
      }
    }
    return events;
  }

  /// Formatteert de gebeurtenissen van één week. Een wisselreeks is al
  /// als één event berekend; losse wijzigingen blijven losse regels.
  String _formatWeekEvents(List<_MedEvent> events, RapportStrings s) {
    final gesorteerd = events.toList()
      ..sort((a, b) => a.datum.compareTo(b.datum));
    final uit = <String>[];
    for (final e in gesorteerd) {
      if (e.stop) {
        uit.add('*${RapportStrings.fmtDatumKort(e.datum)}: '
            '${s.stoppedEvent(e.naam)}*');
      } else {
        final alt = e.dosis.contains(' / ') ? ' (${s.alternatingWord})' : '';
        uit.add('*${RapportStrings.fmtDatumKort(e.datum)}: '
            '${s.doseChangeEvent(e.naam, e.dosis, e.eenheid)}$alt*');
      }
    }
    return uit.join(' · ');
  }

  // === CORRELATIES ===  // === CORRELATIES ===  // === CORRELATIES ===

  void _buildCorrelation(
    StringBuffer buf,
    RapportStrings s,
    _PeriodData period,
    Map<String, double> pScores,
    DateTime now, {
    DateTime? totDatum,
    required ReportWindow window,
  }) {
    // Slaapduur in drie categorieën; alleen dagen met zowel stemming als
    // slaap (> 0) tellen mee.
    double kortSom = 0, normaalSom = 0, langSom = 0;
    int kortN = 0, normaalN = 0, langN = 0;
    for (final d in period.allDays) {
      if (totDatum != null && !d.isBefore(totDatum)) continue;
      final mood = period.moodOn(d);
      final sleep = period.sleepOn(d);
      if (mood == null || sleep == null) continue;
      if (sleep < 6) {
        kortSom += mood;
        kortN++;
      } else if (sleep <= 9.5) {
        normaalSom += mood;
        normaalN++;
      } else {
        langSom += mood;
        langN++;
      }
    }
    final paired = kortN + normaalN + langN;

    // Dagritme (P-Score) vs stemming, op dezelfde dagelijkse stemmingsbron.
    double hoogPSom = 0, laagPSom = 0;
    int hoogPN = 0, laagPN = 0;
    for (final d in period.allDays) {
      if (totDatum != null && !d.isBefore(totDatum)) continue;
      final mood = period.moodOn(d);
      final p = pScores[_dateStr(d)];
      if (mood == null || p == null) continue;
      if (p >= 3.5) {
        hoogPSom += mood;
        hoogPN++;
      } else {
        laagPSom += mood;
        laagPN++;
      }
    }

    // Medicatietrouw vs stemming.
    double highAdhMood = 0, lowAdhMood = 0;
    int highAdhCount = 0, lowAdhCount = 0;
    int adherenceDays = 0;
    for (final d in period.allDays.reversed) {
      if (totDatum != null && !d.isBefore(totDatum)) continue;
      final mood = period.moodOn(d);
      if (mood == null) continue;
      int dTaken = 0, dExpected = 0;
      for (final group in period.medicationGroups) {
        final dose = _countGroupDoses(period, d, group, now);
        dTaken += dose.taken;
        dExpected += dose.expected;
      }
      if (dExpected == 0) continue;
      adherenceDays++;
      final pct = dTaken * 100 / dExpected;
      if (pct >= 90) {
        highAdhMood += mood;
        highAdhCount++;
      } else if (pct < 70) {
        lowAdhMood += mood;
        lowAdhCount++;
      }
    }

    String gem(double? som, int n) =>
        n == 0 ? '–' : RapportStrings.fmtMood(som! / n);

    buf.writeln('## ${s.correlationsTitle}');
    buf.writeln();

    buf.writeln('### ${s.sleepMoodTitle} (n=$paired)');
    buf.writeln();
    buf.writeln('| ${s.sleepCategory} | ${s.daysColumn} | ${s.avgMood} |');
    buf.writeln('|----------------|-------|---------------|');
    buf.writeln('| ${s.sleepShortLabel} | n=$kortN | ${gem(kortSom, kortN)} |');
    buf.writeln('| ${s.sleepNormalLabel} | n=$normaalN | ${gem(normaalSom, normaalN)} |');
    buf.writeln('| ${s.sleepLongLabel} | n=$langN | ${gem(langSom, langN)} |');
    buf.writeln();
    buf.writeln(s.correlationSleepNote(paired));
    buf.writeln();

    buf.writeln('### ${s.rhythmMoodTitle} (n=${hoogPN + laagPN})');
    buf.writeln();
    buf.writeln('| ${s.rhythmStability} | ${s.daysColumn} | ${s.avgMood} |');
    buf.writeln('|----------------|-------|---------------|');
    buf.writeln('| ${s.rhythmHighLabel} | n=$hoogPN | ${gem(hoogPSom, hoogPN)} |');
    buf.writeln('| ${s.rhythmLowLabel} | n=$laagPN | ${gem(laagPSom, laagPN)} |');
    buf.writeln();
    buf.writeln(s.correlationRhythmNote(hoogPN + laagPN));
    buf.writeln();

    // Medicatie-trouw vs Stemming: als één van de buckets leeg is (bijv.
    // 100% therapietrouw, dus geen dagen met lage trouw) is er geen
    // vergelijking mogelijk. Dan klapt de subsectie in tot één compacte
    // regel onder Correlaties — geen aparte H3-kop plus voetnoot.
    if (highAdhCount > 0 && lowAdhCount > 0) {
      buf.writeln('### ${s.correlationTitle} (n=$adherenceDays)');
      buf.writeln();
      buf.writeln(
          s.correlationHighAdherence(highAdhMood / highAdhCount, highAdhCount));
      buf.writeln(
          s.correlationLowAdherence(lowAdhMood / lowAdhCount, lowAdhCount));
      final diff = (highAdhMood / highAdhCount) - (lowAdhMood / lowAdhCount);
      buf.writeln();
      buf.writeln(s.correlationDiff(diff));
      buf.writeln();
      buf.writeln(s.correlationAdherenceNote(adherenceDays));
      buf.writeln();
    } else {
      final inhoud = highAdhCount > 0
          ? s.correlationHighOnly(highAdhMood / highAdhCount, highAdhCount)
          : lowAdhCount > 0
              ? s.correlationLowOnly(lowAdhMood / lowAdhCount, lowAdhCount)
              : s.correlationAdherenceNoData;
      buf.writeln('- **${s.correlationTitle}**: $inhoud');
      buf.writeln();
    }
  }

  // === 3. SAMENVATTING ===

  void _buildSummary(
    StringBuffer buf,
    RapportStrings s,
    _WeeklyTotals totals,
  ) {
    buf.writeln('## ${s.summaryTitle}');
    buf.writeln();
    buf.writeln(
        '| ${s.summaryMetric} | ${s.summaryPeriodValue} | ${s.summaryLast7} | ${s.bandwidth} |');
    buf.writeln('|---------|----------------|-----------------|-------------------------|');
    final dagenTotaal = totals.completedDays;
    final dagenActief = totals.activeCompletedDays;
    // Eerlijke compleetheid: alleen '100% compleet' als stemming én slaap
    // daadwerkelijk elke afgeronde dag hebben. Anders toont de uitsplitsing
    // (stemming X/Y, slaap X/Y) precies wat er mist.
    final compleet = dagenTotaal > 0 &&
        totals.moodCount >= dagenTotaal &&
        totals.sleepCount >= dagenTotaal;
    final deels = totals.todayHasEntries ? ' ${s.vandaagDeels}' : '';
    buf.writeln(
        '| **${s.daysActiveLabel}** | ${s.dagenVanAfgeronde(dagenActief, dagenTotaal)} '
        '${s.dagenUitsplitsing(dagenTotaal, totals.moodCount, totals.sleepCount)}$deels | – | '
        '${compleet ? s.completePct(100) : '–'} |');

    String l7mood() => totals.l7MoodN == 0
        ? '–'
        : '${RapportStrings.fmtMood(totals.l7MoodSum / totals.l7MoodN)} (n=${totals.l7MoodN})';
    String l7sleep() => totals.l7SleepN == 0
        ? '–'
        : '${s.formatHours(totals.l7SleepSum / totals.l7SleepN)} (n=${totals.l7SleepN})';
    String l7p() => totals.l7PN == 0
        ? '–'
        : '${RapportStrings.fmt1(totals.l7PSum / totals.l7PN)} (n=${totals.l7PN})';

    if (totals.moodCount > 0) {
      buf.writeln(
          '| **${s.avgMoodLong}** | ${RapportStrings.fmtMood(totals.totalMood / totals.moodCount)} (n=${totals.moodCount}) | '
          '${l7mood()} | '
          '${RapportStrings.fmtMood(totals.moodMin!)} ${s.to} ${RapportStrings.fmtMood(totals.moodMax!)} |');
    }
    if (totals.sleepCount > 0) {
      buf.writeln(
          '| **${s.avgSleepDuration}** | ${s.formatHours(totals.totalSleep / totals.sleepCount)} (n=${totals.sleepCount}) | '
          '${l7sleep()} | '
          '${s.formatHours(totals.sleepMin!)} – ${s.formatHours(totals.sleepMax!)} |');
    }
    if (totals.pScoreDays > 0) {
      final avgP = totals.totalPScore / totals.pScoreDays;
      // Het SRT-percentage is het gemiddelde van de maximale P-Score (5.0):
      // 'X% van max'. Daarnaast expliciet hoe vaak het doel is gehaald.
      buf.writeln(
          '| **${s.avgPScore}** | ${RapportStrings.fmt1(avgP)} / 5.0 '
          '(${s.srtVanMax((avgP / 5 * 100).round())} · '
          '${s.srtDoel(totals.pGoalDays, totals.pScoreDays)}) | '
          '${l7p()} | '
          '${RapportStrings.fmt1(totals.pMin!)} – ${RapportStrings.fmt1(totals.pMax!)} |');
    }
    final gepland = totals.upcomingToday > 0
        ? ' · ${totals.upcomingToday} ${s.geplandVanavond}'
        : '';
    String l7meds() => totals.l7Intake == 0
        ? '–'
        : '${totals.l7Taken} / ${totals.l7Intake} '
            '(${(totals.l7Taken * 100 / totals.l7Intake).round()}%)';
    if (totals.intakeCount > 0) {
      final pct = (totals.takenCount * 100 / totals.intakeCount).round();
      buf.writeln(
          '| **${s.fixedMedicationLabel}** | ${totals.takenCount} / ${totals.intakeCount} ${s.verstrekenDoses} ($pct%)$gepland | '
          '${l7meds()} | – |');
    } else if (totals.hasScheduledDoses) {
      buf.writeln(
          '| **${s.fixedMedicationLabel}** | 0 / 0 ${s.verstrekenDoses}$gepland | – | – |');
    }

    buf.writeln();
  }

  // === 3. DAGBOEK ===

  Future<void> _buildDagboek(
    StringBuffer buf,
    RapportStrings s,
    String startStr,
    String endStr,
    _PeriodData period,
    Map<String, double> pScores,
  ) async {
    final dagboekEntries = await db.getDagboekRange(startStr, endStr);
    if (dagboekEntries.isEmpty) return;

    double totalScore = 0;
    int scoreCount = 0;
    final scoreCounts = <int, int>{};
    for (final entry in dagboekEntries) {
      final sc = _extractDouble(entry['score']);
      if (sc != null) {
        totalScore += sc;
        scoreCount++;
        scoreCounts[sc.toInt()] = (scoreCounts[sc.toInt()] ?? 0) + 1;
      }
    }
    buf.writeln('## ${s.dagboekNewestFirst}');
    buf.writeln();
    if (scoreCount > 0) {
      final breakdown = (scoreCounts.keys.toList()..sort((a, b) => b.compareTo(a)))
          .map((score) => '${scoreCounts[score]}×$score')
          .join(', ');
      buf.writeln(
          '> **${s.dagboekGemiddeldeLabel}:** ${RapportStrings.fmt1(totalScore / scoreCount)} ($breakdown) · **${s.dagboekAantalLabel}:** ${dagboekEntries.length}');
      buf.writeln();
    }
    for (final entry in dagboekEntries.reversed) {
      final dateStr = RapportStrings.fmtDatumStr(entry['date']?.toString() ?? '?');
      final tekst = entry['tekst']?.toString() ?? '';
      final score = _extractDouble(entry['score']);
      if (tekst.isNotEmpty) {
        // Kerncijfers van diezelfde dag direct in de kopregel; metrieken die
        // voor die dag ontbreken vallen netjes weg (geen null of lege delen).
        final iso = entry['date']?.toString() ?? '';
        final dag = DateTime.tryParse(iso);
        buf.writeln('- **${s.dagboekEntryRegel(
          dateStr,
          score: score,
          stemming: dag == null ? null : period.moodOn(dag),
          slaapUren: dag == null ? null : period.sleepOn(dag),
          pScore: pScores[iso],
        )}**');
        buf.writeln('  > ${tekst.trim()}');
      }
      for (final n in notitiesUitTekst(entry['notities']?.toString())) {
        buf.writeln('  > **${n.tijd}** — ${n.tekst}');
      }
    }
    buf.writeln();
  }

  // === 4. MEDICATIE — OVERZICHT & VERLOOP ===

  Future<void> _buildMedicationSection(
    StringBuffer buf,
    RapportStrings s,
    _PeriodData period,
    DateTime now,
    ReportWindow window,
  ) async {
    if (period.medicationConfigs.isEmpty) return;

    // Groepeer over ALLE configs (ook gestopte) op naam+dosis+eenheid:
    // inname-historie van een gestopte variant telt mee voor het middel.
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final med in period.medicationConfigs) {
      groups.putIfAbsent(_PeriodData.medGroupKey(med), () => []).add(med);
    }

    buf.writeln('## ${s.medicationCourseTitle}');
    buf.writeln();

    final startStr = _dateStr(period.startDate);
    final endStr = _dateStr(period.endDate);

    final uitvoer = <({DateTime? laatste, List<String> regels})>[];

    for (final group in groups.values) {
      final actives = group.where(_PeriodData.isActiveMedication).toList();
      final ids = group.map((m) => _asInt(m['id'])).toList();

      // Innames van alle varianten samenvoegen per datum.
      final byDate = <String, Map<String, dynamic>>{};
      for (final id in ids) {
        final rows = await db.getMedicationIntakeForMedication(id);
        for (final r in rows) {
          final d = r['date']?.toString() ?? '';
          if (d.isEmpty) continue;
          if (d.compareTo(startStr) < 0 || d.compareTo(endStr) > 0) continue;
          final current = byDate[d];
          // Bij dubbele rijen wint de variant met de hoogste inname.
          if (current == null) {
            byDate[d] = r;
            continue;
          }
          final cur = _isTaken(current) ? 1 : 0;
          final neu = _isTaken(r) ? 1 : 0;
          if (neu > cur) byDate[d] = r;
        }
      }

      final dosis = RapportStrings.fmtDose(group.first['dosering']?.toString() ?? '');
      final eenheid = (group.first['eenheid']?.toString() ?? '').trim();
      final dosisLabel = [dosis, eenheid].where((x) => x.isNotEmpty).join(' ');
      final takenCount = byDate.values.where(_isTaken).length;

      final name = formatMedName(
          (actives.isNotEmpty ? actives.first : group.first)['naam']?.toString() ?? '');
      if (name.isEmpty) continue;

      // Schema's van álle varianten (gestopt of niet).
      final scheds = <Map<String, dynamic>>[];
      for (final m in group) {
        scheds.addAll(period.schedulesFor(_asInt(m['id'])));
      }

      final regels = <String>[];
      DateTime? laatste;

      // --- PRN (zo nodig): geen schema, dus geen verwachtingen ----------
      if (scheds.isEmpty) {
        // PRN-innames gegroepeerd per werkelijke dosering: de dosering staat
        // er altijd bij, ook als die binnen de periode varieert (dan per
        // doseringsgroep).
        final genomen = byDate.entries.where((e) => _isTaken(e.value)).toList()
          ..sort((a, b) => a.key.compareTo(b.key));
        final perDosis = <String, List<String>>{};
        for (final e in genomen) {
          final raw = (e.value['dosering']?.toString() ?? '').trim();
          final dl = raw.isEmpty
              ? (dosisLabel.isNotEmpty ? dosisLabel : '?')
              : [RapportStrings.fmtDose(raw), eenheid]
                  .where((x) => x.isNotEmpty)
                  .join(' ');
          perDosis.putIfAbsent(dl, () => []).add(e.key);
        }

        void voegPrnToe(String kop) {
          if (genomen.isEmpty) {
            final dosisDeel =
                dosisLabel.isEmpty ? '' : '$dosisLabel — ';
            regels.add('$kop — $dosisDeel${s.prnZeroTaken}');
            return;
          }
          if (perDosis.length == 1) {
            final dosis = perDosis.keys.first;
            final data =
                perDosis[dosis]!.reversed.map(_shortDateStr).join(', ');
            regels.add(
                '$kop — $dosis — ${s.prnTakenOn(perDosis[dosis]!.length)} $data');
            return;
          }
          regels.add('$kop — ${genomen.length}× ${s.takenWord}:');
          for (final dosis in perDosis.keys.toList()..sort()) {
            final data =
                perDosis[dosis]!.reversed.map(_shortDateStr).join(', ');
            regels
                .add('  - $dosis — ${s.prnTakenOn(perDosis[dosis]!.length)} $data');
          }
        }

        final suffix = dosisLabel.isEmpty ? '' : ', $dosisLabel';
        if (actives.isNotEmpty) {
          if (genomen.isEmpty) {
            voegPrnToe('- **$name** (PRN$suffix)');
          } else {
            laatste = DateTime.tryParse(genomen.last.key);
            voegPrnToe('- **$name** (PRN)');
          }
        } else if (takenCount > 0) {
          laatste = DateTime.tryParse(genomen.last.key);
          final stopLabel =
              _gestoptLabel(period, group, genomen.last.key) ?? s.stoppedTag;
          final soort = _medSoortTag(period, group, byDate);
          final label = soort == null ? stopLabel : '$soort, $stopLabel';
          voegPrnToe('- **$name** ($label)');
        }
        if (regels.isNotEmpty) uitvoer.add((laatste: laatste, regels: regels));
        continue;
      }

      // --- Stopdatum: laatste dag vóór de stop telt nog mee --------------
      DateTime? stopDate;
      if (actives.isEmpty) {
        for (final m in group) {
          final d = period.stopDateOf(m);
          if (d != null && (stopDate == null || d.isAfter(stopDate))) stopDate = d;
        }
      }

      // --- Vast schema: telling per dosis, alleen verstreken/ingenomen ----
      final missed = <DateTime>[];
      var expectedDoses = 0, takenDoses = 0;
      for (final d in period.allDays) {
        final row = byDate[_dateStr(d)];
        final takenToday = row != null && _isTaken(row);
        for (final t in period.doseTimesOn(group, d)) {
          if (takenToday) {
            expectedDoses++;
            takenDoses++;
            continue;
          }
          if (isDoseDue(date: d, scheduledTime: t, now: now)) {
            expectedDoses++;
            if (!missed.contains(d)) missed.add(d);
          }
        }
      }

      if (expectedDoses == 0) {
        // (Vrijwel) geen verwachte doses in de periode: alleen innames tonen.
        if (takenCount == 0) continue;
        final takenDays = byDate.entries
            .where((e) => _isTaken(e.value))
            .map((e) => e.key)
            .toList()
          ..sort();
        laatste = DateTime.tryParse(takenDays.last);
        final stopLabel =
            _gestoptLabel(period, group, takenDays.last) ?? s.stoppedTag;
        final soort = _medSoortTag(period, group, byDate);
        final label = soort == null ? stopLabel : '$soort, $stopLabel';
        regels.add(
            '- **$name** ($label) — $takenCount× ingenomen op: ${takenDays.reversed.map(_shortDateStr).join(', ')}');
        uitvoer.add((laatste: laatste, regels: regels));
        continue;
      }

      final pct = (takenDoses * 100 / expectedDoses).round();
      final stopSuffix =
          stopDate == null ? '' : ' · ${s.stoppedOn(_shortDate(stopDate))}';
      final soort = actives.isEmpty ? _medSoortTag(period, group, byDate) : null;
      final soortSuffix = soort == null ? '' : ' · $soort';
      regels.add(
          '- **$name** — $takenDoses/$expectedDoses ${s.medDoseCount(expectedDoses)} ($pct%)$soortSuffix$stopSuffix');

      // Zelfde runs als het weekoverzicht: één bron voor doseerperiodes.
      final perDag = <String, String>{};
      for (final entry in byDate.entries) {
        if (!_isTaken(entry.value)) continue;
        final raw = entry.value['dosering']?.toString().trim() ?? '';
        perDag[entry.key] = RapportStrings.fmtDose(
            raw.isNotEmpty ? raw : (dosis.isNotEmpty ? dosis : '?'));
      }
      final runs = buildDoseRuns(
        buildDailyDoseRecords(doseByDate: perDag, window: window),
      );

      // Nieuwste eerst, zodat de huidige dosering bovenaan staat.
      for (final run in runs.reversed) {
        final range = run.totalDays == 1
            ? _shortDate(run.startDate)
            : '${_shortDate(run.startDate)} ${s.dateRangeJoiner} ${_shortDate(run.endDate)}';
        final unit = eenheid.isNotEmpty ? ' $eenheid' : '';
        final label = run.isAlternating
            ? '${run.regimenLabel}$unit ${s.alternatingWord}'
            : '${run.regimenLabel}$unit';
        regels.add(
            '  - $range: $label (${run.takenDays}/${run.totalDays} ${s.takenWord})');
      }
      if (missed.isNotEmpty) {
        final aflopend = (missed.toList()..sort()).reversed;
        regels.add('  - ${s.missedOnLabel} ${aflopend.map(_shortDate).join(', ')}');
      }

      for (final k in byDate.keys) {
        final d = DateTime.tryParse(k);
        if (d != null && (laatste == null || d.isAfter(laatste))) laatste = d;
      }
      uitvoer.add((laatste: laatste, regels: regels));
    }

    // Middelen met de meest recente inname bovenaan.
    uitvoer.sort((a, b) {
      final da = a.laatste;
      final db = b.laatste;
      if (da == null && db == null) return 0;
      if (da == null) return 1;
      if (db == null) return -1;
      return db.compareTo(da);
    });
    for (final e in uitvoer) {
      for (final r in e.regels) {
        buf.writeln(r);
      }
    }
    buf.writeln();
  }

  String _shortDate(DateTime d) => RapportStrings.fmtDatumKort(d);

  String _shortDateStr(String iso) => RapportStrings.fmtDatumKortStr(iso);

  bool _isTaken(Map<String, dynamic> row) {
    final v = row['aantal_ingenomen'];
    if (v is int) return v > 0;
    if (v is String) return (int.tryParse(v) ?? 0) > 0;
    return false;
  }

  // === 6. EPISODES ===

  Future<void> _buildEpisodes(
    StringBuffer buf,
    RapportStrings s,
    _PeriodData period,
  ) async {
    final episodes = await db.getEpisodes(limit: 20);
    final periodsInReport = episodes.where((e) {
      try {
        final sd = DateTime.parse(e['start_date'] as String);
        return sd.isAfter(
            period.startDate.subtract(const Duration(days: 30)));
      } catch (_) {
        return false;
      }
    }).toList();

    if (periodsInReport.isEmpty) return;

    buf.writeln('## ${s.episodesTitle}');
    buf.writeln();
    for (var ep in periodsInReport) {
      final type = s.episodeLabel(ep['episode_type'] as String);
      final start = ep['start_date'];
      final end = ep['end_date'] ?? s.ongoing;
      buf.writeln('- **$type**: ${_formatDateStr(start)} — ${_formatDateStr(end)}');
    }
    buf.writeln();
  }

  // === 7. ACTIEF MEDICATIESCHEMA ===

  Future<void> _buildMedicationSchema(
    StringBuffer buf,
    RapportStrings s,
    _PeriodData period,
  ) async {
    if (period.activeMedications.isEmpty) return;

    buf.writeln('## ${s.medSchema}');
    buf.writeln();
    for (final med in period.activeMedications) {
      final id = _asInt(med['id']);
      final name = formatMedName(med['naam']?.toString() ?? '');
      if (name.isEmpty) continue;
      final dosis = RapportStrings.fmtDose(med['dosering']?.toString() ?? '?');
      final eenheid = med['eenheid']?.toString() ?? '';
      final scheds = period.schedulesFor(id);
      final times = scheds
          .map((sched) => sched['reminder_time']?.toString() ?? '')
          .where((t) => t.isNotEmpty)
          .toSet()
          .join(', ');
      final soort = scheds.isEmpty ? s.medAsNeeded : s.medFixed;
      final tijden = times.isEmpty ? '' : ' — $times';
      final created = med['created_at']?.toString();
      final sinds = (created == null || created.isEmpty)
          ? ''
          : ' *(${s.since(RapportStrings.fmtDatumStr(created))})*';
      buf.writeln('- **$name**: $dosis $eenheid — $soort$tijden$sinds');
      // Latest blood level
      final level = await db.getLatestMedicationLevel(id);
      if (level != null && level['bloedspiegel'] != null) {
        buf.writeln('  - ${s.lastBloodLevel}: ${level['bloedspiegel']} ${level['eenheid'] ?? 'mmol/L'} (${_formatDateStr(level['date'] as String)})');
      }
    }
    buf.writeln();
  }

  // === 8. PRODROMAL WARNINGS ===

  Future<void> _buildProdromalWarnings(
    StringBuffer buf,
    RapportStrings s,
    int days,
  ) async {
    final recentWarnings = await db.getRecentProdromalTrends(days);
    if (recentWarnings.isEmpty) return;
    final totalWarnings = recentWarnings.fold<int>(
        0, (sum, d) => sum + (d['warning_count'] as int? ?? 0));
    if (totalWarnings <= 0) return;

    buf.writeln('## ${s.warnings}');
    buf.writeln();
    buf.writeln(s.totalWarnings(totalWarnings));
    buf.writeln();
    for (var day in recentWarnings) {
      final count = day['warning_count'] as int? ?? 0;
      if (count > 0) {
        buf.writeln(
            '- ${RapportStrings.fmtDatumStr(day['date']?.toString() ?? '')}: ${s.warningsCount(count)}');
      }
    }
    buf.writeln();
  }

  // === 9. CRISIS PLAN ===

  Future<void> _buildCrisisPlan(StringBuffer buf, RapportStrings s) async {
    final crisisPlan = await db.getCrisisPlan();
    final filledPlans =
        crisisPlan.where((s) => (s['content'] as String?)?.isNotEmpty == true).toList();
    if (filledPlans.isEmpty) return;

    buf.writeln('## ${s.crisisPlan}');
    buf.writeln();
    for (final section in filledPlans) {
      buf.writeln('### ${s.sectionTitle(section['section'] as String)}');
      buf.writeln(section['content']);
      buf.writeln();
    }
  }

  /// Generate a compact JSON report for data sharing
  Future<Map<String, dynamic>> generateJSONReport({int days = 30}) async {
    final now = DateTime.now();
    final startDate = periodStart(now, days);
    final startStr = _dateStr(startDate);

    final report = <String, dynamic>{
      'report_type': 'ritme_lcm_report',
      'generated_at': now.toIso8601String(),
      'period_days': days,
    };

    // Settings (anonymized - only target times)
    final settings = await db.getSettings();
    if (settings != null) {
      report['target_times'] = {
        'opstaan': settings['target_opstaan'],
        'slapen': settings['target_slapen'],
        'contact': settings['target_contact'],
        'werk': settings['target_werk'],
        'eten': settings['target_eten'],
      };
    }

    // Daily logs
    final dailyLogs = await db.getDailyLogs();
    final filteredLogs = dailyLogs.where((l) {
      final d = l['date']?.toString() ?? '';
      return d.compareTo(startStr) >= 0;
    }).map((l) => {
      'date': l['date'],
      'stemming_hoog': l['stemming_hoog'],
      'stemming_laag': l['stemming_laag'],
      'gesplitste_stemming': l['gesplitste_stemming'],
      'sleep_hours': l['sleep_hours'],
      'life_event': l['life_event'],
      'alcohol_middelen': l['alcohol_middelen'],
    }).toList();
    report['daily_logs'] = filteredLogs;

    // Episodes
    final episodes = await db.getEpisodes(limit: 50);
    report['episodes'] = episodes;

    // Medication
    report['medication_configs'] = await db.getMedicationConfigsAll();

    return report;
  }

  /// Genereer een compacte CSV-export van de dagelijkse data. Handig voor
  /// Excel of andere analyse-tools; waarnemingen die niet ingevuld zijn
  /// blijven leeg (geen `0`), zodat lege-velden onderscheiden blijven.
  Future<String> generateCsvReport({int days = 30}) async {
    final now = DateTime.now();
    final startDate = periodStart(now, days);
    final startStr = _dateStr(startDate);

    final dailyLogs = await db.getDailyLogs();
    final rows = dailyLogs.where((l) {
      final d = l['date']?.toString() ?? '';
      return d.compareTo(startStr) >= 0;
    }).toList()
      ..sort((a, b) =>
          (a['date'] as String).compareTo(b['date'] as String));

    final buf = StringBuffer();
    buf.writeln('date,mood_high,split_mood,sleep_hours,life_event');

    for (final l in rows) {
      final date = l['date']?.toString() ?? '';
      final ho = _extractDouble(l['stemming_hoog']);
      final split = _extractDouble(l['gesplitste_stemming']);
      final sleep = _extractDouble(l['sleep_hours']) ??
          _extractDouble(l['uren_slaap']);
      final event = (l['life_event']?.toString() ?? '')
          .replaceAll('"', '""');
      buf.writeln([
        date,
        ho == null ? '' : _fmt(ho),
        split == null ? '' : _fmt(split),
        sleep == null ? '' : _fmt(sleep),
        '"$event"',
      ].join(','));
    }

    return buf.toString();
  }

  String _formatNL(DateTime d) => RapportStrings.fmtDatum(d);

  String _formatDateStr(String? dateStr) =>
      dateStr == null ? '...' : RapportStrings.fmtDatumStr(dateStr);

}

String _dateStr(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

int _asInt(dynamic val) {
  if (val is int) return val;
  if (val == null) return 0;
  return int.tryParse('$val') ?? 0;
}

double? _extractDouble(dynamic val) {
  if (val == null) return null;
  if (val is num) return val.toDouble();
  if (val is String) return double.tryParse(val);
  return null;
}

String _fmt(double v) => RapportStrings.fmt1(v);

