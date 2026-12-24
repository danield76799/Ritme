part of 'hive_database_helper.dart';

/// Crisisplan, voortekenen-checklist & logs, episoden, stemmingschecks en
/// dagboek.
mixin _HiveClinicalMixin on _HiveBase {
  Future<void> _seedProdromalChecklistIfEmpty() async {
    if (_prodromalChecklist.isNotEmpty) return;

    final defaults = [
      // Manie/hypomanie voortekenen
      {'category': 'manie', 'sign': 'Minder slaap nodig dan normaal', 'sort_order': 1, 'enabled': 1},
      {'category': 'manie', 'sign': 'Racing thoughts / gedachten die racen', 'sort_order': 2, 'enabled': 1},
      {'category': 'manie', 'sign': 'Meer energie dan normaal', 'sort_order': 3, 'enabled': 1},
      {'category': 'manie', 'sign': 'Sneller praten dan normaal', 'sort_order': 4, 'enabled': 1},
      {'category': 'manie', 'sign': 'Verhoogde prikkelbaarheid', 'sort_order': 5, 'enabled': 1},
      {'category': 'manie', 'sign': 'Meer uitgeven / risicogedrag', 'sort_order': 6, 'enabled': 1},
      {'category': 'manie', 'sign': 'Grotere plannen / grandioos denken', 'sort_order': 7, 'enabled': 1},
      {'category': 'manie', 'sign': 'Afleidbaar / slechte concentratie', 'sort_order': 8, 'enabled': 1},
      // Depressie voortekenen
      {'category': 'depressie', 'sign': 'Minder interesse in activiteiten', 'sort_order': 9, 'enabled': 1},
      {'category': 'depressie', 'sign': 'Vermoeidheid / weinig energie', 'sort_order': 10, 'enabled': 1},
      {'category': 'depressie', 'sign': 'Somberheid / verdriet', 'sort_order': 11, 'enabled': 1},
      {'category': 'depressie', 'sign': 'Meer slapen dan normaal', 'sort_order': 12, 'enabled': 1},
      {'category': 'depressie', 'sign': 'Eetlust verandering', 'sort_order': 13, 'enabled': 1},
      {'category': 'depressie', 'sign': 'Concentratieproblemen', 'sort_order': 14, 'enabled': 1},
      {'category': 'depressie', 'sign': 'Terugtrekken uit sociale contacten', 'sort_order': 15, 'enabled': 1},
      {'category': 'depressie', 'sign': 'Gevoelens van waardeloosheid', 'sort_order': 16, 'enabled': 1},
      // Gemengd/stress voortekenen
      {'category': 'gemengd', 'sign': 'Verhoogde stress / spanning', 'sort_order': 17, 'enabled': 1},
      {'category': 'gemengd', 'sign': 'Piekeren / malen', 'sort_order': 18, 'enabled': 1},
      {'category': 'gemengd', 'sign': 'Lichamelijke onrust', 'sort_order': 19, 'enabled': 1},
      {'category': 'gemengd', 'sign': 'Conflicten met anderen', 'sort_order': 20, 'enabled': 1},
    ];

    for (final item in defaults) {
      final sortOrder = item['sort_order'] is int ? item['sort_order'] as int : int.tryParse(item['sort_order'].toString()) ?? 0;
      final id = _nieuweSleutel(_prodromalChecklist) + sortOrder;
      final data = Map<String, dynamic>.from(item);
      data['id'] = id;
      await _prodromalChecklist.put(id, data);
    }
  }

  // ===================
  // BIPOIRE STOORNIS v3 (Hive stubs — web fallback)
  // ===================

  @override
  Future<List<Map<String, dynamic>>> getProdromalChecklist() async {
    return _prodromalChecklist.toMap().entries.map((entry) {
      final map = Map<String, dynamic>.from(entry.value);
      if (!map.containsKey('id')) {
        map['id'] = entry.key;
      }
      // Preserve id and sort_order as int, keep others as-is
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        if (key == 'id' || key == 'sort_order') {
          cleanMap[key] = value is int ? value : int.tryParse(value.toString()) ?? 0;
        } else if (key == 'enabled') {
          cleanMap[key] = value == 1 || value == '1' || value == true;
        } else {
          cleanMap[key] = value?.toString() ?? value;
        }
      });
      return cleanMap;
    }).toList()
      ..sort((a, b) {
        final aOrder = a['sort_order'] is int ? a['sort_order'] : int.tryParse(a['sort_order']?.toString() ?? '0') ?? 0;
        final bOrder = b['sort_order'] is int ? b['sort_order'] : int.tryParse(b['sort_order']?.toString() ?? '0') ?? 0;
        return aOrder.compareTo(bOrder);
      });
  }

  @override
  Future<List<Map<String, dynamic>>> getEnabledProdromalChecklist() async {
    final all = await getProdromalChecklist();
    return all.where((item) {
      final enabled = item['enabled'];
      return enabled == true || enabled == 1 || enabled == '1';
    }).toList();
  }

  @override
  Future<int> insertProdromalSign(Map<String, dynamic> data) async {
    final id = _nieuweSleutel(_prodromalChecklist);
    final cleanData = <String, dynamic>{};
    data.forEach((key, value) {
      if (key == 'id' || key == 'sort_order') {
        cleanData[key] = value is int ? value : int.tryParse(value.toString()) ?? 0;
      } else if (key == 'enabled') {
        cleanData[key] = value == true || value == 1 || value == '1' ? 1 : 0;
      } else {
        cleanData[key] = value?.toString() ?? value;
      }
    });
    cleanData['id'] = id;
    cleanData['enabled'] = cleanData['enabled'] ?? 1;
    await _prodromalChecklist.put(id, cleanData);
    return id;
  }

  @override
  Future<int> updateProdromalSign(int id, Map<String, dynamic> data) async {
    final cleanData = <String, dynamic>{};
    data.forEach((key, value) {
      if (key == 'id' || key == 'sort_order') {
        cleanData[key] = value is int ? value : int.tryParse(value.toString()) ?? 0;
      } else if (key == 'enabled') {
        cleanData[key] = value == true || value == 1 || value == '1' ? 1 : 0;
      } else {
        cleanData[key] = value?.toString() ?? value;
      }
    });
    cleanData['id'] = id;
    await _prodromalChecklist.put(id, cleanData);
    return 1;
  }

  @override
  Future<int> deleteProdromalSign(int id) async {
    await _prodromalChecklist.delete(id);
    return 1;
  }

  @override
  Future<int> insertProdromalLog(Map<String, dynamic> data) async {
    final id = _nieuweSleutel(_prodromalLogs);
    final cleanData = <String, dynamic>{};
    data.forEach((key, value) {
      cleanData[key] = value?.toString() ?? value;
    });
    cleanData['id'] = id;
    await _prodromalLogs.put(id, cleanData);
    return id;
  }

  @override
  Future<void> upsertProdromalLog(Map<String, dynamic> data) async {
    final date = data['date']?.toString();
    final checklistId = data['checklist_id'];
    if (date == null || checklistId == null) return;
    
    // Find existing log for this date + checklist_id
    final existing = _prodromalLogs.toMap().entries.where((entry) {
      return entry.value['date'] == date && entry.value['checklist_id'].toString() == checklistId.toString();
    }).toList();
    
    if (existing.isNotEmpty) {
      // Update existing
      final id = existing.first.key;
      final updated = Map<String, dynamic>.from(existing.first.value);
      data.forEach((key, value) {
        updated[key] = value?.toString() ?? value;
      });
      await _prodromalLogs.put(id, updated);
    } else {
      // Insert new
      await insertProdromalLog(data);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> getProdromalLogs(String date) async {
    return _prodromalLogs.toMap().entries.where((entry) {
      return entry.value['date'] == date;
    }).map((entry) {
      final map = Map<String, dynamic>.from(entry.value);
      if (!map.containsKey('id')) {
        map['id'] = entry.key;
      }
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        if (key == 'present' || key == 'severity' || key == 'checklist_id') {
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

  @override
  Future<Map<String, dynamic>?> getProdromalSummary(String date) async {
    final logs = await getProdromalLogs(date);
    final checklist = await getProdromalChecklist();
    
    int manieCount = 0;
    int depressieCount = 0;
    int gemengdCount = 0;
    
    for (var log in logs) {
      if ((log['present'] ?? 0) == 1) {
        final cid = log['checklist_id'];
        final item = checklist.firstWhere(
          (c) => c['id'].toString() == cid.toString(),
          orElse: () => <String, dynamic>{},
        );
        final category = item['category']?.toString() ?? '';
        if (category == 'manie') {
          manieCount++;
        } else if (category == 'depressie') {
          depressieCount++;
        } else if (category == 'gemengd') {
          gemengdCount++;
        }
      }
    }
    
    return {
      'date': date,
      'manie_count': manieCount,
      'depressie_count': depressieCount,
      'gemengd_count': gemengdCount,
      'total': manieCount + depressieCount + gemengdCount,
    };
  }

  @override
  Future<List<Map<String, dynamic>>> getRecentProdromalTrends(int days) async {
    final now = DateTime.now();
    final cutoff = now.subtract(Duration(days: days));
    
    // Group logs by date and count warnings per day
    final Map<String, int> countsByDate = {};
    
    for (var entry in _prodromalLogs.toMap().entries) {
      final log = Map<String, dynamic>.from(entry.value);
      final dateStr = log['date']?.toString() ?? '';
      if (dateStr.isEmpty) continue;
      
      try {
        final logDate = DateTime.parse(dateStr);
        if (logDate.isBefore(cutoff)) continue;
        
        final present = log['present'] is int ? log['present'] : int.tryParse(log['present']?.toString() ?? '0') ?? 0;
        if (present == 1) {
          countsByDate[dateStr] = (countsByDate[dateStr] ?? 0) + 1;
        }
      } catch (e) {
        AppLogger.warning(
          'Ongeldige datum in voortekenen-log overgeslagen: $dateStr',
          error: e,
        );
      }
    }
    
    final result = countsByDate.entries.map((e) {
      return <String, dynamic>{
        'date': e.key,
        'warning_count': e.value,
      };
    }).toList();
    
    result.sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    return result;
  }

  @override
  Future<String?> getLastProdromalDate() async {
    String? lastDate;
    for (var entry in _prodromalLogs.toMap().entries) {
      final log = Map<String, dynamic>.from(entry.value);
      final dateStr = log['date']?.toString() ?? '';
      if (dateStr.isEmpty) continue;
      if (lastDate == null || dateStr.compareTo(lastDate) > 0) {
        lastDate = dateStr;
      }
    }
    return lastDate;
  }

  @override
  Future<void> copyProdromalLogs(String fromDate, String toDate) async {
    // Delete existing logs for target date first
    final existingKeys = _prodromalLogs.toMap().entries
        .where((e) => e.value['date'] == toDate)
        .map((e) => e.key)
        .toList();
    for (var key in existingKeys) {
      await _prodromalLogs.delete(key);
    }

    // Copy logs from source date
    final sourceLogs = await getProdromalLogs(fromDate);
    for (var log in sourceLogs) {
      final newLog = Map<String, dynamic>.from(log);
      newLog['date'] = toDate;
      newLog.remove('id');
      await insertProdromalLog(newLog);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> getCrisisPlan() async {
    return _crisisPlan.toMap().entries.map((entry) {
      final map = Map<String, dynamic>.from(entry.value);
      // Ensure id is always present and is an int
      map['id'] = entry.key;
      return map;
    }).toList()
      ..sort((a, b) {
        final aOrder = int.tryParse(a['sort_order']?.toString() ?? '0') ?? 0;
        final bOrder = int.tryParse(b['sort_order']?.toString() ?? '0') ?? 0;
        return aOrder.compareTo(bOrder);
      });
  }

  @override
  Future<int> insertCrisisPlanSection(Map<String, dynamic> data) async {
    final id = _nieuweSleutel(_crisisPlan);
    final cleanData = <String, dynamic>{};
    data.forEach((key, value) {
      cleanData[key] = value?.toString() ?? value;
    });
    cleanData['id'] = id;
    await _crisisPlan.put(id, cleanData);
    return id;
  }

  @override
  Future<int> updateCrisisPlanSection(int id, Map<String, dynamic> data) async {
    final cleanData = <String, dynamic>{};
    data.forEach((key, value) {
      cleanData[key] = value?.toString() ?? value;
    });
    cleanData['id'] = id;
    await _crisisPlan.put(id, cleanData);
    return 1;
  }

  @override
  Future<int> updateCrisisPlanSectionBySection(String section, Map<String, dynamic> data) async {
    // Find the entry with matching section key
    final entries = _crisisPlan.toMap().entries.toList();
    for (final entry in entries) {
      final map = Map<String, dynamic>.from(entry.value);
      if (map['section'] == section) {
        final cleanData = <String, dynamic>{};
        data.forEach((key, value) {
          cleanData[key] = value?.toString() ?? value;
        });
        cleanData['id'] = entry.key;
        cleanData['section'] = section; // Keep the section key
        await _crisisPlan.put(entry.key, cleanData);
        return 1;
      }
    }
    return 0; // No matching section found
  }

  @override
  Future<int> deleteCrisisPlanSection(int id) async {
    await _crisisPlan.delete(id);
    return 1;
  }

  @override
  Future<int> insertEpisode(Map<String, dynamic> data) async {
    final id = _nieuweSleutel(_episodeLogs);
    final clean = Map<String, dynamic>.from(data);
    clean['id'] = id;
    clean.forEach((key, value) {
      clean[key] = value?.toString() ?? value;
    });
    await _episodeLogs.put(id, clean);
    return id;
  }

  @override
  Future<int> updateEpisode(int id, Map<String, dynamic> data) async {
    final existing = _episodeLogs.get(id);
    if (existing == null) return 0;
    final merged = Map<String, dynamic>.from(existing);
    merged.addAll(data);
    merged['id'] = id;
    await _episodeLogs.put(id, merged);
    return 1;
  }

  @override
  Future<List<Map<String, dynamic>>> getEpisodes({String? type, int limit = 50}) async {
    var values = _episodeLogs.toMap().values.map((e) => Map<String, dynamic>.from(e)).toList();
    if (type != null) {
      values = values.where((e) => e['episode_type'] == type).toList();
    }
    values.sort((a, b) {
      final da = a['start_date']?.toString() ?? '';
      final db = b['start_date']?.toString() ?? '';
      return db.compareTo(da);
    });
    return values.take(limit).toList();
  }

  @override
  Future<Map<String, dynamic>?> getActiveEpisode() async {
    final values = _episodeLogs.toMap().values.map((e) => Map<String, dynamic>.from(e));
    final active = values.where((e) => e['end_date'] == null).toList();
    active.sort((a, b) {
      final da = a['start_date']?.toString() ?? '';
      final db = b['start_date']?.toString() ?? '';
      return db.compareTo(da);
    });
    return active.isNotEmpty ? active.first : null;
  }

  @override
  Future<int> endEpisode(int id, String endDate) async {
    final existing = _episodeLogs.get(id);
    if (existing == null) return 0;
    final merged = Map<String, dynamic>.from(existing);
    merged['end_date'] = endDate;
    merged['id'] = id;
    await _episodeLogs.put(id, merged);
    return 1;
  }

  @override
  Future<int> deleteEpisode(int id) async {
    await _episodeLogs.delete(id);
    return 1;
  }

  @override
  Future<int> insertMedicationLevel(Map<String, dynamic> data) async => 0;

  @override
  Future<List<Map<String, dynamic>>> getMedicationLevels(int medicationId) async {
    return [];
  }

  @override
  Future<Map<String, dynamic>?> getLatestMedicationLevel(int medicationId) async => null;

  // ---- MOOD ASSESSMENT ----

  @override
  Future<int> upsertMoodAssessment(Map<String, dynamic> data) async {
    final date = data['date'] as String;
    data['id'] = date;
    await _moodAssessment.put(date, data);
    return 1;
  }

  @override
  Future<Map<String, dynamic>?> getMoodAssessment(String date) async {
    final value = _moodAssessment.get(date);
    if (value == null) return null;
    return Map<String, dynamic>.from(value as Map);
  }

  @override
  Future<List<Map<String, dynamic>>> getMoodAssessmentRange(
    String startDate,
    String endDate,
  ) async {
    final results = <Map<String, dynamic>>[];
    for (final key in _moodAssessment.keys) {
      final date = key.toString();
      if (date.compareTo(startDate) >= 0 && date.compareTo(endDate) <= 0) {
        results.add(Map<String, dynamic>.from(_moodAssessment.get(key) as Map));
      }
    }
    results.sort(
      (a, b) => (a['date'] as String).compareTo(b['date'] as String),
    );
    return results;
  }

  // ---- DAGBOEK (daily journal) ----

  @override
  Future<int> upsertDagboek(Map<String, dynamic> data) async {
    final date = data['date'] as String;
    data['id'] = date;
    await _dagboekBox.put(date, data);
    return 1;
  }

  @override
  Future<Map<String, dynamic>?> getDagboek(String date) async {
    final value = _dagboekBox.get(date);
    if (value == null) return null;
    return Map<String, dynamic>.from(value as Map);
  }

  @override
  Future<List<Map<String, dynamic>>> getDagboekRange(
    String startDate,
    String endDate,
  ) async {
    final results = <Map<String, dynamic>>[];
    for (final key in _dagboekBox.keys) {
      final date = key.toString();
      if (date.compareTo(startDate) >= 0 && date.compareTo(endDate) <= 0) {
        results.add(Map<String, dynamic>.from(_dagboekBox.get(key) as Map));
      }
    }
    results.sort(
      (a, b) => (a['date'] as String).compareTo(b['date'] as String),
    );
    return results;
  }
}
