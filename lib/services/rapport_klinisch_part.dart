part of 'rapport_generator.dart';

/// Medicatie-overzicht & verloop, episodes, actief schema, voortekenen en
/// crisisplan.
mixin _RapportKlinischMixin on _RapportBase {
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

      final name = RapportGenerator.formatMedName(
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
          if (RapportGenerator.isDoseDue(date: d, scheduledTime: t, now: now)) {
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
      final name = RapportGenerator.formatMedName(med['naam']?.toString() ?? '');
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
}
