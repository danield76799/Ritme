part of 'rapport_generator.dart';

/// Stemmingscheck, weekoverzicht, correlaties, samenvatting en dagboek.
mixin _RapportOverzichtMixin on _RapportBase {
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
      } else if (RapportGenerator.isDoseDue(date: day, scheduledTime: t, now: now)) {
        expected++;
      }
    }
    return (expected: expected, taken: taken);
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
    for (final week in RapportGenerator.periodWeeks(period.startDate, period.endDate)) {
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
      final naam = RapportGenerator.formatMedName((group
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
      final naam = RapportGenerator.formatMedName(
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
}
