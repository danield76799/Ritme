part of 'hive_database_helper.dart';

/// Daglogs, slaapregistratie, SRM-activiteiten en bijbehorende eenmalige
/// migraties.
mixin _HiveDailyLogsMixin on _HiveBase {
  // ===================
  // DAILY LOGS
  // ===================
  
  @override
  Future<int> insertDailyLog(String date, Map<String, dynamic> data) async {
    data['id'] = date;
    await _dailyLogs.put(date, data);
    return 1;
  }

  @override
  Future<List<Map<String, dynamic>>> getDailyLogs() async {
    final logs = _dailyLogs.toMap().entries.map((entry) {
      final map = Map<String, dynamic>.from(entry.value);
      if (!map.containsKey('id')) {
        map['id'] = entry.key;
      }
      return Map<String, dynamic>.from(map);
    }).toList();
    
    // Group by date and MERGE all entries per date (vragenlijst schrijft
    // onder date-key, slaap-log onder int-key — samennemen i.p.v. winner
    // kiezen, anders verdwijnt stemming_hoog uit de dagrij).
    //
    // TWEE DINGEN DIE HIER MISGINGEN:
    //
    // 1. `insertSleepLog` zette elke ochtend-check-in als NIEUWE rij neer. Wie
    //    de bedtijd corrigeerde kreeg dus een tweede slaaprij ernaast, en deze
    //    merge laat de EERST geziene waarde winnen — de oude. De gecorrigeerde
    //    slaapduur stond wél in de opslag maar kwam nooit op het scherm. De
    //    slaapvelden komen daarom nu uit de rij met het HOOGSTE numerieke id
    //    (de laatst geschreven slaaprij).
    //
    // 2. `bed_time` betekent per rij iets ANDERS: de avond-check-in schrijft de
    //    bedtijd van DIE avond (onder de datum-sleutel), de ochtend-check-in de
    //    bedtijd van de avond ERVOOR (onder een numerieke sleutel). De
    //    datum-rij moet daarom voorrang houden — anders overschrijft de
    //    ochtendrij de avond en klopt de "je ging gisteren om X naar bed"-regel
    //    niet meer.
    Map<String, Map<String, dynamic>> mergedLogsByDate = {};
    final nieuwsteSlaaprij = <String, Map<String, dynamic>>{};
    final avondBedTijd = <String, String>{};
    int latestNumericId = 0;

    int numeriekId(Map<String, dynamic> rij) {
      final raw = rij['id'];
      if (raw is num) return raw.toInt();
      return int.tryParse(raw?.toString() ?? '') ?? 0;
    }

    for (var log in logs) {
      final date = log['date']?.toString();
      if (date == null) continue;

      final existing = mergedLogsByDate[date];
      if (existing == null) {
        mergedLogsByDate[date] = log;
      } else {
        // Merge: vul ontbrekende velden aan (bestaande niet-null waarden winnen)
        existing.forEach((k, v) {
          if (v != null && log[k] == null) log[k] = v;
        });
        log.forEach((k, v) {
          if (v != null && (existing[k] == null)) existing[k] = v;
        });
        mergedLogsByDate[date] = existing;
      }

      // Nieuwste slaaprij per datum onthouden.
      if (log['sleep_hours'] != null) {
        final vorige = nieuwsteSlaaprij[date];
        if (vorige == null || numeriekId(log) >= numeriekId(vorige)) {
          nieuwsteSlaaprij[date] = log;
        }
      }

      // Bedtijd van de avond-check-in (datum-sleutel) apart houden.
      if (log['id']?.toString() == date &&
          (log['bed_time']?.toString().isNotEmpty ?? false)) {
        avondBedTijd[date] = log['bed_time'].toString();
      }

      // Hoogste numerieke id bijhouden (voor 'meest recent'-volgorde)
      final idNum = numeriekId(log);
      if (idNum > latestNumericId) latestNumericId = idNum;
    }

    // Slaapvelden uit de NIEUWSTE slaaprij; de avond-bedtijd houdt voorrang.
    mergedLogsByDate.forEach((date, rij) {
      final slaap = nieuwsteSlaaprij[date];
      if (slaap != null) {
        if (slaap['sleep_hours'] != null) rij['sleep_hours'] = slaap['sleep_hours'];
        if (slaap['wake_time'] != null) rij['wake_time'] = slaap['wake_time'];
      }
      final bed = avondBedTijd[date];
      if (bed != null) rij['bed_time'] = bed;
    });

    // Zorg dat elke dagrij het hoogste id draagt (consistentie met oud gedrag)
    for (var log in mergedLogsByDate.values) {
      final idNum = log['id'] is num
          ? (log['id'] as num).toInt()
          : int.tryParse(log['id'].toString()) ?? 0;
      if (idNum < latestNumericId) log['id'] = latestNumericId;
    }

    final groupedLogs = mergedLogsByDate.values.toList();
    groupedLogs.sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));
    return groupedLogs;
  }

  @override
  Future<List<Map<String, dynamic>>> getDailyLogsForWeek() async {
    final now = DateTime.now();
    final weekAgo = now.subtract(const Duration(days: 7));
    return getDailyLogsRange(
      '${weekAgo.year}-${weekAgo.month.toString().padLeft(2, '0')}-${weekAgo.day.toString().padLeft(2, '0')}',
      '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
    );
  }

  /// Batch query voor Hive: filter op datumrange
  @override
  Future<List<Map<String, dynamic>>> getDailyLogsRange(String startDate, String endDate) async {
    final logs = await getDailyLogs();
    return logs.where((log) {
      final date = log['date']?.toString() ?? '';
      return date.compareTo(startDate) >= 0 && date.compareTo(endDate) <= 0;
    }).toList();
  }

  /// Batch query voor Hive: filter op datumrange
  @override
  Future<List<Map<String, dynamic>>> getSrmActivitiesRange(String startDate, String endDate) async {
    final allActivities = _srmActivities.toMap().entries.map((entry) {
      final map = Map<String, dynamic>.from(entry.value);
      if (!map.containsKey('id')) map['id'] = entry.key;
      return map;
    }).toList();
    return allActivities.where((activity) {
      final date = activity['date']?.toString() ?? '';
      return date.compareTo(startDate) >= 0 && date.compareTo(endDate) <= 0;
    }).toList();
  }

  @override
  Future<Map<String, dynamic>?> getDailyLog(String date) async {
    final data = _dailyLogs.get(date);
    if (data == null) return null;
    final map = Map<String, dynamic>.from(data);
    if (!map.containsKey('id')) {
      map['id'] = date;
    }
    // Ensure all values are properly typed
    final cleanMap = <String, dynamic>{};
    map.forEach((key, value) {
      cleanMap[key] = value?.toString() ?? value;
    });
    return cleanMap;
  }

  @override
  Future<int> upsertDailyLog(Map<String, dynamic> data) async {
    final date = data['date'] as String;
    final cleanData = <String, dynamic>{};
    data.forEach((key, value) {
      cleanData[key] = value?.toString() ?? value;
    });
    cleanData['id'] = date;
    cleanData['date'] = date.toString();
    await _dailyLogs.put(date, cleanData);
    return 1;
  }

  // ===================
  // SLEEP TRACKING
  // ===================
  
  @override
  Future<int> insertSleepLog(String date, String bedTime, String wakeTime, int awakeMinutes) async {
    // Wakker-gelegen is maximaal 4 uur (240 min). Langere invoer (of
    // gerestorede data) wordt hier afgekapt tot de limiet.
    final geclampteWakker = awakeMinutes.clamp(0, 240);
    // Deze rij hoort bij de OCHTEND-check-in: bed_time is de bedtijd van de
    // avond ERVÓÓR. De avond-check-in schrijft dezelfde datum onder de
    // datum-sleutel met bed_time van DIE avond — dat zijn twee verschillende
    // betekenissen, dus deze rij mag die nooit overschrijven.
    //
    // Maar hij mag zichzelf ook niet blijven stapelen: eerder deed elke
    // ochtend-check-in `_nextId++` en zette er een NIEUWE rij naast. Wie zijn
    // bedtijd corrigeerde kreeg zo een tweede slaaprij, en de lezer pakte de
    // oudste — de correctie kwam nooit op het scherm. Daarom: bestaat er al een
    // ochtendrij voor deze datum, werk die dan bij.
    dynamic bestaandeSleutel;
    for (final entry in _dailyLogs.toMap().entries) {
      final sleutelIsDatum = entry.key.toString() == date;
      final isSlaaprij = entry.value['date']?.toString() == date &&
          entry.value['sleep_hours'] != null;
      if (!sleutelIsDatum && isSlaaprij) {
        bestaandeSleutel = entry.key;
        break;
      }
    }

    final id = bestaandeSleutel ?? _nieuweSleutel(_dailyLogs);
    await _dailyLogs.put(id, {
      'id': id,
      'date': date.toString(),
      'bed_time': bedTime.toString(),
      'wake_time': wakeTime.toString(),
      'awake_minutes': geclampteWakker,
      'sleep_hours':
          _calculateSleepHours(bedTime, wakeTime, geclampteWakker),
    });
    return id;
  }

  @override
  Future<Map<String, dynamic>?> getSleepLog(String date) async {
    final logs = _dailyLogs.toMap().entries.where((entry) {
      return entry.value['date'] == date && entry.value['bed_time'] != null;
    }).toList();
    
    if (logs.isEmpty) return null;
    
    // Twee soorten rows voor dezelfde datum:
    //  - date-string row (avond-checkin): bed_time = de bedtijd van DIE avond ✓
    //  - int-key row (ochtend-checkin insertSleepLog): bed_time = bedtijd van de
    //    avond ERVÓÓR ✗ — die mag de avond-bedtijd nooit overschrijven.
    // Kies daarom de date-string row als die bed_time heeft; anders de laatste row.
    Map<String, dynamic>? best;
    for (final entry in logs) {
      final keyIsDate = entry.key is String;
      final hasBed = entry.value['bed_time'] != null &&
          entry.value['bed_time'].toString().isNotEmpty;
      if (keyIsDate && hasBed) {
        best = Map<String, dynamic>.from(entry.value);
        if (!best.containsKey('id')) best['id'] = entry.key;
        return best;
      }
    }
    best = Map<String, dynamic>.from(logs.last.value);
    if (!best.containsKey('id')) {
      best['id'] = logs.last.key;
    }
    return best;
  }

  double _calculateSleepHours(String bedTime, String wakeTime, int awakeMinutes) {
    try {
      final bedParts = bedTime.split(':');
      final wakeParts = wakeTime.split(':');
      
      int bedHour = int.parse(bedParts[0]);
      int bedMinute = int.parse(bedParts[1]);
      int wakeHour = int.parse(wakeParts[0]);
      int wakeMinute = int.parse(wakeParts[1]);
      
      int bedMinutes = bedHour * 60 + bedMinute;
      int wakeMinutes = wakeHour * 60 + wakeMinute;
      
      if (wakeMinutes < bedMinutes) {
        wakeMinutes += 24 * 60;
      }
      
      int totalMinutes = wakeMinutes - bedMinutes - awakeMinutes;
      return totalMinutes / 60.0;
    } catch (e) {
      return 0.0;
    }
  }

  // ===================
  // SRM ACTIVITIES
  // ===================
  
  @override
  Future<int> insertSrmActivity(String date, String activityType, String? actualTime, int? pScore, int? srtPoint, {String? targetTime}) async {
    // Find existing record for this date + activity
    final existing = _srmActivities.values.where((e) =>
      e['date'] == date && e['activity_type'] == activityType
    ).toList();

    if (existing.isNotEmpty) {
      // Update existing record - use first found record's key
      final key = _srmActivities.keyAt(
        _srmActivities.values.toList().indexOf(existing.first)
      );
      await _srmActivities.put(key, {
        'id': key,
        'date': date.toString(),
        'activity_type': activityType.toString(),
        'actual_time': actualTime?.toString(),
        'p_score': pScore,
        'srt_point': srtPoint,
        'target_time': targetTime?.toString(),
      });
      // Na een backup-restore staan SRM-rijen onder string-sleutels
      // (box.put(key.toString(), …)). Een String teruggeven uit deze
      // Future<int> gooit "type 'String' is not a subtype of
      // 'FutureOr<int>'" — zet hem daarom expliciet om.
      return key is int ? key : (int.tryParse(key.toString()) ?? 0);
    } else {
      // Insert new record with smaller ID
      final id = _nieuweSleutel(_srmActivities);
      await _srmActivities.put(id, {
        'id': id,
        'date': date.toString(),
        'activity_type': activityType.toString(),
        'actual_time': actualTime?.toString(),
        'p_score': pScore,
        'srt_point': srtPoint,
        'target_time': targetTime?.toString(),
      });
      return id;
    }
  }

  @override
  Future<int> insertSrmActivityMap(Map<String, dynamic> data) async {
    // Wordt gebruikt door backup-restore. `_nextId++` begon bij elke start op 1,
    // dus een restore overschreef de eerste rijen van de box (id 1, 2, 3 …).
    // Dezelfde veilige teller als de rest van dit bestand.
    final id = _nieuweSleutel(_srmActivities);
    final cleanData = <String, dynamic>{};
    data.forEach((key, value) {
      cleanData[key] = value?.toString() ?? value;
    });
    cleanData['id'] = id;
    await _srmActivities.put(id, cleanData);
    return id;
  }

  @override
  Future<List<Map<String, dynamic>>> getSrmActivities(String date) async {
    return _srmActivities.toMap().entries.where((entry) {
      return entry.value['date'] == date;
    }).map((entry) {
      final map = Map<String, dynamic>.from(entry.value);
      if (!map.containsKey('id')) {
        map['id'] = entry.key;
      }
      // Ensure all values are properly typed
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        if (key == 'p_score' || key == 'srt_point') {
          // Keep numeric fields as int
          if (value is int) {
            cleanMap[key] = value;
          } else if (value is String) {
            cleanMap[key] = int.tryParse(value) ?? 0;
          } else {
            cleanMap[key] = 0;
          }
        } else {
          cleanMap[key] = value?.toString() ?? value;
        }
      });
      return cleanMap;
    }).toList();
  }

  /// Migreer bestaande activiteiten: p_score=1 zonder target_time -> p_score=3
  Future<void> migrateOldPScores() async {
    int migrated = 0;
    for (var entry in _srmActivities.toMap().entries) {
      final data = entry.value;
      final pScore = data['p_score'];
      final targetTime = data['target_time'];
      
      // Als p_score=1 en er is geen target_time, upgrade naar 3
      if (pScore == 1 && (targetTime == null || targetTime.toString().isEmpty || targetTime == '--:--')) {
        final updated = Map<String, dynamic>.from(data);
        updated['p_score'] = 3;
        await _srmActivities.put(entry.key, updated);
        migrated++;
      }
    }
    if (migrated > 0) {
      AppLogger.debug('SRT migratie: $migrated activiteiten opgewaardeerd van p_score 1 naar 3');
    }
  }

  /// Eenmalige opruiming van de dubbele dag-/slaaprijen die door de oude
  /// writers zijn ontstaan.
  ///
  /// `insertSleepLog` zette elke ochtend-check-in als nieuwe rij neer, dus een
  /// gecorrigeerde dag had meerdere slaaprijen. De lezer pakt nu de nieuwste
  /// (zie getDailyLogs), maar de oude rijen blijven anders voor altijd staan.
  /// Deze migratie laat per datum één slaaprij over — de laatst geschreven —
  /// en ruimt de rest op. De dagrij onder de datum-sleutel blijft ongemoeid,
  /// want die draagt de avond-bedtijd en de vragenlijstvelden.
  Future<void> migrateDubbeleSlaaprijen() async {
    const marker = 'migratie_dubbele_slaaprijen_v1';
    if (_settings.get(marker) == true) return;

    // Groepeer slaaprijen (niet-datum-sleutel) per datum.
    final perDatum = <String, List<dynamic>>{};
    for (final k in _dailyLogs.keys) {
      if (k.toString() == '') continue;
      final v = _dailyLogs.get(k);
      if (v == null) continue;
      final datum = v['date']?.toString();
      if (datum == null) continue;
      final isDatumSleutel = k.toString() == datum;
      if (isDatumSleutel) continue;              // dagrij: nooit aanraken
      if (v['sleep_hours'] == null) continue;    // geen slaaprij
      perDatum.putIfAbsent(datum, () => []).add(k);
    }

    int opgeruimd = 0;
    for (final entry in perDatum.entries) {
      final sleutels = entry.value;
      if (sleutels.length < 2) continue;
      // Bewaar de sleutel met het hoogste nummer = laatst geschreven.
      sleutels.sort((a, b) {
        final na = a is int ? a : int.tryParse(a.toString()) ?? 0;
        final nb = b is int ? b : int.tryParse(b.toString()) ?? 0;
        return na.compareTo(nb);
      });
      final bewaren = sleutels.last;
      for (final k in sleutels) {
        if (k == bewaren) continue;
        await _dailyLogs.delete(k);
        opgeruimd++;
      }
    }

    await _settings.put(marker, true);
    if (opgeruimd > 0) {
      AppLogger.debug('Slaapmigratie: $opgeruimd dubbele slaaprijen opgeruimd');
    }
  }

  /// Dubbele medicatie-configs samenvoegen (eenmalig bij opstarten).
  ///
  /// Ontstaan door de oude backup-restore: die schreef elke config met een
  /// NIEUW gegenereerde id, terwijl de intake-rijen naar de ORIGINELE id
  /// bleven wijzen. Na een restore stonden er dus twee rijen met dezelfde
  /// naam (bv. twee keer "Lurasidon") en ging een dosisupdate maar naar de
  /// ene helft. De backup-restore zet sinds 1161070 op de originele id terug,
  /// maar bestaande duplicaten bleven dan staan — deze migratie ruimt ze op.
  ///
  /// Strategie: per naamgroep (naam genormaliseerd, case-insensitief) blijft
  /// de rij met de LAAGSTE id over — dat is de oorspronkelijke rij waarnaar
  /// de intake-historie verwijst. De dubbel(s) worden verwijderd. Als de
  /// dubbel een hogere dosering droeg (de gebruiker had de dosis via de
}
