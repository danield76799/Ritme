import '../service_locator.dart';
import 'dose_runs.dart';
import 'report_window.dart';
import 'rapport_strings.dart';
import '../utils/dagboek_notities.dart';


part 'rapport_period_data.dart';
part 'rapport_overzicht_part.dart';
part 'rapport_klinisch_part.dart';

abstract class _RapportBase {
  String _formatNL(DateTime d) => RapportStrings.fmtDatum(d);

  String _formatDateStr(String? dateStr) =>
      dateStr == null ? '...' : RapportStrings.fmtDatumStr(dateStr);

  bool _isTaken(Map<String, dynamic> row) {
    final v = row['aantal_ingenomen'];
    if (v is int) return v > 0;
    if (v is String) return (int.tryParse(v) ?? 0) > 0;
    return false;
  }
}

/// Generates comprehensive reports for bipolar disorder management
/// Life Chart Method (LCM) style for healthcare providers
class RapportGenerator extends _RapportBase
    with _RapportOverzichtMixin, _RapportKlinischMixin {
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
    if (window.hasOngoingDay) {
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
    }
    return totals;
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

