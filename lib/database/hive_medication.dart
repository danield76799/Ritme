part of 'hive_database_helper.dart';

/// Medicatieconfiguraties, -schema's, -innames en sleutel-/duplicaatmigraties.
mixin _HiveMedicationMixin on _HiveBase {

  /// Eenmalige normalisatie bij opstarten: verplaats alle string-sleutels
  /// naar int-sleutels. Bestaan beide varianten van dezelfde id, dan wint de
  /// int-entry (die is door de nieuwere codepaden geschreven en kan een
  /// verwijder-markering bevatten); de string-variant wordt verwijderd.
  /// Zonder dit blijven medicatie-rijen dubbel staan na een restore.
  Future<void> normaliseerMedicationConfigSleutels() async {
    try {
      final box = _medicationConfig;
      var verplaatst = 0;
      for (final key in box.keys.toList()) {
        if (key is! String) continue;
        final n = int.tryParse(key);
        if (n == null) continue;
        final stringVal = box.get(key);
        if (box.containsKey(n)) {
          // Beide varianten bestaan: SAMENVOEGEN i.p.v. iets weggooien.
          // De int-entry is de nieuwere (door de app geschreven) variant;
          // de string-entry komt uit de backup-restore. We behouden alle
          // velden uit beide, en een 'deleted'-markering in één van beide
          // wint altijd (een verwijdering mag nooit stilletjes ongedaan
          // gemaakt worden).
          final intEntry = Map<String, dynamic>.from(box.get(n) as Map);
          final stringEntry = Map<String, dynamic>.from(stringVal as Map);
          final merged = <String, dynamic>{...stringEntry, ...intEntry};
          final deleted = intEntry['deleted'] ?? stringEntry['deleted'];
          if (deleted != null) merged['deleted'] = deleted;
          await box.put(n, merged);
          await box.delete(key);
          verplaatst++;
        } else if (stringVal != null) {
          await box.put(n, Map<String, dynamic>.from(stringVal as Map));
          await box.delete(key);
          verplaatst++;
        }
      }
      AppLogger.debug('medicatie-config sleutels genormaliseerd: $verplaatst verplaatst');
    } catch (e) {
      AppLogger.error('Normaliseren medicatie-sleutels mislukt', error: e);
    }
  }

  /// vraag bijgewerkt op de originele rij) wint NIETS automatisch: de laagste
  /// id-rij behoudt zijn eigen dosering, want de dosering is een medische
  /// waarde die we niet stilletjes kiezen. Intake-rijen die naar een
  /// verwijderde dubbel wijzen worden verplaatst naar de behouden rij —
  /// er kan geen historie verloren gaan omdat beide rijen dezelfde inname-
  /// rijen deelden (per (medication_id, date) bestaat er maar één rij).
  Future<void> migrateDubbeleMedicatieConfigs() async {
    const marker = 'migratie_dubbele_medicatie_configs_v2';
    if (_settings.get(marker) == true) return;

    // LET OP: deze migratie verwijderde voorheen 'dubbele' medicijn-kaarten
    // op naam. Daarmee werden ook bewust bestaande, verschillende kaarten
    // met dezelfde naam (bijv. vast + zo-nodig) verwijderd, met verlies van
    // inname-historie tot gevolg. Dat gedrag is verwijderd. Dubbele kaarten
    // zijn met de huidige app niet meer mogelijk via herstel/restore, dus er
    // is niets meer om op te ruimen. We zetten hier alleen de marker zodat
    // deze functie nooit meer iets doet.
    await _settings.put(marker, true);
    return;

  }

  @override
  Future<int> insertMedicationConfig(String naam, String? dosering, String? eenheid, {bool reminderEnabled = true, bool zoNodig = false}) async {
    try {
      // Use a smaller ID to avoid 32-bit integer overflow
      final id = _nieuweSleutel(_medicationConfig); // Max 999,999
      final data = {
        'id': id,
        'naam': naam.toString(),
        'dosering': dosering?.toString() ?? '',
        'eenheid': eenheid?.toString() ?? '',
        'reminder_enabled': (!zoNodig && reminderEnabled) ? '1' : '0', // Store as string for consistency
        'zo_nodig': zoNodig ? '1' : '0',
      };
      await _medicationConfig.put(id, data);
      return id;
    } catch (e) {
      AppLogger.error('ERROR in insertMedicationConfig', error: e);
      rethrow;
    }
  }

  @override
  Future<int> upsertMedicationConfigById(int id, String naam, String? dosering, String? eenheid, {bool reminderEnabled = true, bool zoNodig = false}) async {
    // Schrijft de config op de GEGEVEN hive-sleutel. Bestaat hij al, dan
    // worden de velden bijgewerkt (overige sleutels blijven staan); bestaat
    // hij niet, dan wordt hij aangemaakt. Backup-restore zet hiermee configs
    // terug op hun originele id, zodat intake-rijen (die op die id wijzen)
    // weer kloppen en er geen dubbele kaarten ontstaan.
    final key = _configKey(id);
    final existing = _medicationConfig.get(key);
    final data = Map<String, dynamic>.from(existing ?? {});
    data['id'] = id;
    data['naam'] = naam.toString();
    data['dosering'] = dosering?.toString() ?? '';
    data['eenheid'] = eenheid?.toString() ?? '';
    data['reminder_enabled'] = (!zoNodig && reminderEnabled) ? '1' : '0';
    data['zo_nodig'] = zoNodig ? '1' : '0';
    // soft-delete-markeer van een eerdere sessie ongedaan maken: de backup is
    // de waarheid.
    data.remove('deleted');
    await _medicationConfig.put(key, data);
    return id;
  }

  @override
  Future<int> deleteMedicationConfig(int id, {String? stoppedAt}) async {
    // Soft-delete, zelfde als de SQLite-kant (database_helper.dart): het
    // medicijn verdwijnt uit de lijst maar de INNAME-HISTORIE BLIJFT. Eerder
    // wiste deze methode alle intakes van dat medicijn mee (cascade), waardoor
    // het verwijderen van één dag met terugwerkende kracht je hele historie
    // leegmaakte — je zag daarna nergens meer dat je het ooit genomen had.
    //
    // Schedules BLIJVEN staan: ze worden bij heractiveren weer gebruikt
    // (herinneringen gaan anders voorgoed verloren). De reminderplanner
    // slaat schema's van gestopte middelen gewoon over, dus er gaat niets
    // per ongeluk af. Innames blijven ook staan.
    final key = _configKey(id);
    final bestaand = _medicationConfig.get(key);
    final gemarkeerd = <String, dynamic>{
      ...?bestaand?.cast<String, dynamic>(),
      'id': id,
      'deleted': '1',
      'stopped_at': (stoppedAt ?? DateTime.now().toIso8601String().substring(0, 10)),
    };
    await _medicationConfig.put(key, gemarkeerd);
    return 1;
  }

  @override
  Future<int> reactivateMedicationConfig(int id) async {
    final key = _configKey(id);
    final bestaand = _medicationConfig.get(key);
    if (bestaand == null) return 0;
    final map = Map<String, dynamic>.from(bestaand as Map);
    map.remove('deleted'); // verwijderde-markering opheffen; historie blijft behouden
    map.remove('stopped_at');
    await _medicationConfig.put(key, map);
    return 1;
  }

  @override
  Future<int> updateMedicationStopDate(int id, String stoppedAt) async {
    final key = _configKey(id);
    final bestaand = _medicationConfig.get(key);
    if (bestaand == null) return 0;
    final map = Map<String, dynamic>.from(bestaand as Map);
    map['deleted'] = '1';
    map['stopped_at'] = stoppedAt;
    await _medicationConfig.put(key, map);
    return 1;
  }

  @override
  Future<int> updateMedicationConfig(int id, Map<String, dynamic> data) async {
    final cleanData = <String, dynamic>{};
    data.forEach((key, value) {
      cleanData[key] = value?.toString() ?? value;
    });
    cleanData['id'] = id;
    await _medicationConfig.put(_configKey(id), cleanData);
    return 1;
  }

  @override
  Future<List<Map<String, dynamic>>> getMedicationConfigs() async {
    try {
      return _medicationConfig.toMap().entries.map((entry) {
        final map = Map<String, dynamic>.from(entry.value);
        // Ensure id is present (for backwards compatibility with old data)
        if (!map.containsKey('id')) {
          map['id'] = entry.key;
        }
        // Ensure reminder_enabled has a default value
        if (!map.containsKey('reminder_enabled')) {
          map['reminder_enabled'] = '1';
        }
        // Keep id as int, convert other values to strings
        final cleanMap = <String, dynamic>{};
        map.forEach((key, value) {
          if (key == 'id') {
            cleanMap[key] = value is int ? value : int.tryParse(value.toString()) ?? entry.key;
          } else {
            cleanMap[key] = value?.toString() ?? value;
          }
        });
        return cleanMap;
      }).where((m) {
        final del = m['deleted'];
        return del == null || del == 0 || del == '0' || del == false;
      }).toList();
    } catch (e) {
      AppLogger.error('Error loading medication configs', error: e);
      return [];
    }
  }

  @override
  Future<List<Map<String, dynamic>>> getMedicationConfigsAll() async {
    // Teruggeven wat er werkelijk in de box staat, INCLUSIEF soft-deleted
    // configs: rapport en backup gebruiken dit om de medicatiegeschiedenis
    // compleet te houden. Eerder werd hier abusievelijk de gefilterde lijst
    // teruggegeven, waardoor een verwijderd medicijn compleet uit het
    // rapport verdween (inclusief zijn inname-historie).
    try {
      return _medicationConfig.toMap().entries.map((entry) {
        final map = Map<String, dynamic>.from(entry.value);
        if (!map.containsKey('id')) {
          map['id'] = entry.key is int ? entry.key : int.tryParse(entry.key.toString());
        }
        final cleanMap = <String, dynamic>{};
        map.forEach((key, value) {
          cleanMap[key] = value;
        });
        return cleanMap;
      }).toList();
    } catch (e) {
      AppLogger.error('Error loading all medication configs', error: e);
      return [];
    }
  }

  // ===================
  // MEDICATION SCHEDULE
  // ===================
  
  @override
  Future<List<Map<String, dynamic>>> getMedicationSchedules() async {
    return _medicationSchedule.toMap().entries.map((entry) {
      final map = Map<String, dynamic>.from(entry.value);
      if (!map.containsKey('id')) {
        map['id'] = entry.key;
      }
      // Ensure all values are properly typed
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        cleanMap[key] = value?.toString() ?? value;
      });
      return cleanMap;
    }).toList();
  }

  @override
  Future<int> insertMedicationSchedule(int medicationId, String reminderTime, String daysOfWeek) async {
    // Use smaller ID to avoid 32-bit integer overflow in Hive
    final id = _nieuweSleutel(_medicationSchedule);
    await _medicationSchedule.put(id, {
      'id': id,
      'medication_id': medicationId,
      'reminder_time': reminderTime.toString(),
      'days_of_week': daysOfWeek.toString(),
      'enabled': 1,
    });
    return id;
  }

  @override
  Future<int> updateMedicationSchedule(int id, Map<String, dynamic> data) async {
    data['id'] = id;
    await _medicationSchedule.put(id, data);
    return 1;
  }

  @override
  Future<int> deleteMedicationSchedule(int id) async {
    await _medicationSchedule.delete(id);
    return 1;
  }

  @override
  Future<int> reassignMedicationIntakes(int fromId, int toId) async {
    var count = 0;
    for (final entry in _medicationIntake.toMap().entries) {
      final raw = Map<String, dynamic>.from(entry.value as Map);
      final v = raw['medication_id'];
      final id = v is int ? v : int.tryParse(v?.toString() ?? '') ?? 0;
      if (id == fromId) {
        raw['medication_id'] = toId;
        await _medicationIntake.put(entry.key, raw);
        count++;
      }
    }
    return count;
  }

  @override
  Future<int> deleteMedicationSchedulesForMedication(int medicationId) async {
    var count = 0;
    for (final entry in _medicationSchedule.toMap().entries) {
      final v = entry.value['medication_id'];
      final id = v is int ? v : int.tryParse(v?.toString() ?? '') ?? 0;
      if (id == medicationId) {
        await _medicationSchedule.delete(entry.key);
        count++;
      }
    }
    return count;
  }

  @override
  Future<int> hardDeleteMedicationConfig(int id) async {
    await _medicationConfig.delete(_configKey(id));
    return 1;
  }

  @override
  Future<void> cleanupMedicationSchedulesAndCancelNotifications() async {
    final configs = await getMedicationConfigs();
    final configIds = configs.map((c) => c['id']).toSet();

    final entries = _medicationSchedule.toMap().entries.toList();
    // Group schedules per medication_id and keep only the most recent
    final schedulesByMedId = <dynamic, List<MapEntry<dynamic, dynamic>>>{};
    for (final entry in entries) {
      final map = Map<String, dynamic>.from(entry.value);
      final medId = map['medication_id'];
      schedulesByMedId.putIfAbsent(medId, () => []).add(entry);
    }

    for (final medId in schedulesByMedId.keys.toList()) {
      final medSchedules = schedulesByMedId[medId]!;
      // Delete orphaned schedules (medication doesn't exist)
      final medicationExists = configIds.contains(medId) || configIds.contains(medId?.toString());
      if (!medicationExists) {
        for (final entry in medSchedules) {
          await _medicationSchedule.delete(entry.key);
        }
        continue;
      }

      // Keep only the most recent schedule per medication
      medSchedules.sort((a, b) {
        final idA = a.value['id'] ?? a.key;
        final idB = b.value['id'] ?? b.key;
        final numA = idA is num ? idA.toInt() : int.tryParse(idA.toString()) ?? 0;
        final numB = idB is num ? idB.toInt() : int.tryParse(idB.toString()) ?? 0;
        return numB.compareTo(numA); // descending
      });

      for (int i = 1; i < medSchedules.length; i++) {
        await _medicationSchedule.delete(medSchedules[i].key);
      }
    }
  }

  @override
  Future<List<Map<String, dynamic>>> getScheduledMedicationsForToday() async {
    final today = DateTime.now().weekday;
    final allSchedules = _medicationSchedule.toMap().entries.map((entry) {
      final map = Map<String, dynamic>.from(entry.value);
      if (!map.containsKey('id')) {
        map['id'] = entry.key;
      }
      // Ensure all values are properly typed
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        cleanMap[key] = value?.toString() ?? value;
      });
      return cleanMap;
    }).toList();
    
    return allSchedules.where((schedule) {
      final days = (schedule['days_of_week'] as String).split(',');
      return days.contains(today.toString());
    }).toList();
  }

  @override
  Future<int> confirmMedicationIntake(String date, int medicationId, int confirmed) async {
    // Use smaller ID to avoid 32-bit integer overflow in Hive
    final id = _nieuweSleutel(_medicationIntake);
    await _medicationIntake.put(id, {
      'id': id,
      'date': date.toString(),
      'medication_id': medicationId,
      'aantal_ingenomen': 1,
      'confirmed': confirmed,
      'confirmed_at': confirmed == 1 ? DateTime.now().toIso8601String() : null,
    });
    return id;
  }

  // ===================
  // MEDICATION INTAKE
  // ===================
  
  @override
  Future<int> insertMedicationIntake(String date, int medicationId, int aantal) async {
    // Find existing record for this date + medication.
    //
    // De vergelijking moet TYPE-TOLERANT zijn: de SQLite->Hive migratie zet
    // elke waarde om naar een string (zie de migratie verderop), dus
    // `medication_id` is daar '555' terwijl de UI met int 555 schrijft. Een
    // strikte `==` vond de bestaande rij dan nooit en zette er elke keer een
    // NIEUWE naast — dat is de "tweede inname" die op het scherm verscheen
    // zodra je de dosering van een medicijn aanpaste.
    bool zelfdeMedicijn(dynamic raw) {
      final id = raw is int ? raw : int.tryParse(raw?.toString() ?? '') ?? 0;
      return id == medicationId;
    }

    dynamic bestaandeSleutel;
    for (final e in _medicationIntake.toMap().entries) {
      if (e.value['date'] == date && zelfdeMedicijn(e.value['medication_id'])) {
        bestaandeSleutel = e.key;
        break;
      }
    }

    if (bestaandeSleutel != null) {
      await _medicationIntake.put(bestaandeSleutel, {
        'id': bestaandeSleutel,
        'date': date.toString(),
        'medication_id': medicationId,
        'aantal_ingenomen': aantal,
      });
      return 1;
    }
    // Nog geen rij voor deze dag: nieuwe aanmaken.
    // (Milliseconden-epoch als Hive-sleutel crasht: sleutels moeten < 2^32 zijn.)
    final id = _nieuweSleutel(_medicationIntake);
    await _medicationIntake.put(id, {
      'id': id,
      'date': date.toString(),
      'medication_id': medicationId,
      'aantal_ingenomen': aantal,
    });
    return id;
  }

  @override
  Future<int> insertMedicationIntakeMap(Map<String, dynamic> data) async {
    final date = data['date'] as String;
    final medicationIdRaw = data['medication_id'];
    final medicationId = medicationIdRaw is int
        ? medicationIdRaw
        : (int.tryParse(medicationIdRaw?.toString() ?? '') ?? 0);

    // Zelfde type-tolerantie als insertMedicationIntake: na de migratie staat
    // medication_id als string in de box. Een strikte `==` ziet de bestaande
    // rij niet en maakt een tweede aan — precies de dubbele inname.
    final existing = _medicationIntake.toMap().entries.where((e) {
      final raw = e.value['medication_id'];
      final id = raw is int ? raw : int.tryParse(raw?.toString() ?? '') ?? 0;
      return e.value['date'] == date && id == medicationId;
    }).toList();

    if (existing.isNotEmpty) {
      // Werk de gevonden rij bij — de entries dragen hun sleutel al.
      final key = existing.first.key;
      await _medicationIntake.put(key, {
        ...data,
        'id': key,
        'date': (data['date'] as String?)?.toString() ?? date,
        'medication_id': data['medication_id'] ?? medicationId,
        'aantal_ingenomen': data['aantal_ingenomen'] ?? 0,
      });
      // Idem: string-sleutel na restore omzetten naar int.
      return key is int ? key : (int.tryParse(key.toString()) ?? 0);
    }
    // Nog geen rij: nieuwe aanmaken met kleinere ID tegen 32-bit overflow.
    final id = _nieuweSleutel(_medicationIntake);
    await _medicationIntake.put(id, {
      ...data,
      'id': id,
      'date': (data['date'] as String?)?.toString() ?? date,
      'medication_id': data['medication_id'] ?? medicationId,
      'aantal_ingenomen': data['aantal_ingenomen'] ?? 0,
    });
    return id;
  }

  @override
  Future<List<Map<String, dynamic>>> getMedicationIntake(String date) async {
    try {
      return _medicationIntake.toMap().entries.where((entry) {
        return entry.value['date'] == date;
      }).map((entry) {
        final map = Map<String, dynamic>.from(entry.value);
        if (!map.containsKey('id')) map['id'] = entry.key;
        if (map['medication_id'] is String) {
          map['medication_id'] = int.tryParse(map['medication_id']) ?? 0;
        }
        final raw = map['aantal_ingenomen'];
        if (raw is String) {
          map['aantal_ingenomen'] = int.tryParse(raw) ?? 0;
        } else if (raw == null) {
          map['aantal_ingenomen'] = 0;
        }
        return map;
      }).toList();
    } catch (e) {
      AppLogger.error('Error loading medication intake', error: e);
      return [];
    }
  }

  @override
  Future<List<Map<String, dynamic>>> getMedicationIntakeForMedication(int medicationId) async {
    try {
      return _medicationIntake.toMap().entries.where((entry) {
        final v = entry.value['medication_id'];
        final id = v is int ? v : int.tryParse(v?.toString() ?? '0') ?? 0;
        return id == medicationId;
      }).map((entry) {
        final map = Map<String, dynamic>.from(entry.value);
        if (!map.containsKey('id')) map['id'] = entry.key;
        final raw = map['aantal_ingenomen'];
        if (raw is String) {
          map['aantal_ingenomen'] = int.tryParse(raw) ?? 0;
        } else if (raw == null) {
          map['aantal_ingenomen'] = 0;
        }
        return map;
      }).toList();
    } catch (e) {
      AppLogger.error('Error loading medication intake by med', error: e);
      return [];
    }
  }

  @override
  Future<List<Map<String, dynamic>>> getMedicationIntakeRange(String startDate, String endDate) async {
    try {
      return _medicationIntake.toMap().entries.where((entry) {
        final d = entry.value['date']?.toString() ?? '';
        return d.compareTo(startDate) >= 0 && d.compareTo(endDate) <= 0;
      }).map((entry) {
        final map = Map<String, dynamic>.from(entry.value);
        if (!map.containsKey('id')) map['id'] = entry.key;
        if (map['medication_id'] is String) {
          map['medication_id'] = int.tryParse(map['medication_id']) ?? 0;
        }
        final raw = map['aantal_ingenomen'];
        if (raw is String) {
          map['aantal_ingenomen'] = int.tryParse(raw) ?? 0;
        } else if (raw == null) {
          map['aantal_ingenomen'] = 0;
        }
        return map;
      }).toList();
    } catch (e) {
      AppLogger.error('Error loading medication intake range', error: e);
      return [];
    }
  }
}
