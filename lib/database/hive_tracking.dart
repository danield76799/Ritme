part of 'hive_database_helper.dart';

/// Levensgebeurtenissen, gewichtslogs en medische afspraken.
mixin _HiveTrackingMixin on _HiveBase {
  // ===================
  // LIFE EVENTS
  // ===================
  
  @override
  Future<int> insertLifeEvent(String date, String omschrijving, int invloed) async {
    // Use smaller ID to avoid 32-bit integer overflow in Hive
    final id = _nieuweSleutel(_lifeEvents);
    await _lifeEvents.put(id, {
      'id': id,
      'date': date.toString(),
      'omschrijving': omschrijving.toString(),
      'invloed': invloed,
    });
    return id;
  }

  @override
  Future<int> insertLifeEventMap(Map<String, dynamic> data) async {
    // Use smaller ID to avoid 32-bit integer overflow in Hive
    final id = _nieuweSleutel(_lifeEvents);
    final cleanData = <String, dynamic>{
      'id': id,
      'date': (data['date'] as String?)?.toString() ?? '',
      'omschrijving': (data['omschrijving'] as String?)?.toString() ?? '',
      'invloed': data['invloed'] ?? 0,
    };
    await _lifeEvents.put(id, cleanData);
    return id;
  }

  @override
  Future<List<Map<String, dynamic>>> getLifeEvents(String date) async {
    return _lifeEvents.toMap().entries.where((entry) {
      return entry.value['date'] == date;
    }).map((entry) {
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
  Future<List<Map<String, dynamic>>> getAllLifeEvents() async {
    return _lifeEvents.toMap().entries.map((entry) {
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
    }).toList()
      ..sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
  }

  // ===================
  // WEIGHT LOGS
  // ===================
  
  @override
  Future<int> insertWeightLog(String date, double weight, String? notes) async {
    // Use date as key — one entry per date, automatic upsert
    await _weightLogs.put(date, {
      'id': date.hashCode,
      'date': date,
      'weight': weight,
      'notes': notes?.toString(),
    });
    return date.hashCode;
  }

  @override
  Future<List<Map<String, dynamic>>> getWeightLogs() async {
    return _weightLogs.toMap().entries.map((entry) {
      final map = Map<String, dynamic>.from(entry.value);
      // Use date-based ID for consistency
      final dateStr = map['date']?.toString() ?? entry.key.toString();
      map['id'] = dateStr.hashCode;
      // Ensure weight is a number, not a string
      if (map['weight'] is String) {
        map['weight'] = double.tryParse(map['weight']) ?? 0.0;
      }
      // Ensure all values are properly typed
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        if (key == 'weight') {
          cleanMap[key] = (value is num) ? value.toDouble() : double.tryParse(value.toString()) ?? 0.0;
        } else {
          cleanMap[key] = value?.toString() ?? value;
        }
      });
      return cleanMap;
    }).toList()
      ..sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
  }

  @override
  Future<Map<String, dynamic>?> getLatestWeightLog() async {
    final logs = await getWeightLogs();
    return logs.isNotEmpty ? logs.first : null;
  }

  @override
  Future<int> deleteWeightLog(int id) async {
    // Find entry by hashCode-based id and delete by key
    final entry = _weightLogs.toMap().entries.firstWhere(
      (e) => (e.value['date']?.toString().hashCode ?? e.key.hashCode) == id,
      orElse: () => const MapEntry(null, null),
    );
    if (entry.key != null) {
      await _weightLogs.delete(entry.key);
    }
    return 1;
  }

  // ===================
  // MEDICAL APPOINTMENTS
  // ===================

  /// Leest een DB-waarde als int (Hive bewaart soms String door de
  /// stringify in de getters; formulieren leveren int of String).
  int _leesInt(dynamic v, int fallback) {
    if (v is int) return v;
    return int.tryParse(v?.toString() ?? '') ?? fallback;
  }

  @override
  Future<int> insertMedicalAppointment(Map<String, dynamic> data) async {
    try {
      // Use a smaller ID to avoid 32-bit integer overflow in Hive (max 0xFFFFFFFF)
      final id = _nieuweSleutel(_medicalAppointments);
      
      // Ensure all values are properly typed for Hive.
      // reminder_days MOET als int bewaard blijven: het scherm vergelijkt
      // ermee (dropdown-waardes 0/1/3/7) en plant ermee. Viel eerder weg,
      // waardoor een opgeslagen herinnering als "geen" terugkwam.
      final cleanData = <String, dynamic>{
        'id': id,
        'title': data['title']?.toString() ?? '',
        'doctor_name': data['doctor_name']?.toString() ?? '',
        'location': data['location']?.toString() ?? '',
        'appointment_date': data['appointment_date']?.toString() ?? '',
        'appointment_time': data['appointment_time']?.toString() ?? '',
        'notes': data['notes']?.toString() ?? '',
        'reminder_days': _leesInt(data['reminder_days'], 0),
        'reminder_enabled': data['reminder_enabled']?.toString() ?? '1',
        'created_at': data['created_at']?.toString() ?? DateTime.now().toIso8601String(),
      };

      AppLogger.debug('Hive: Inserting medical appointment with id: $id');
      await _medicalAppointments.put(id, cleanData);
      AppLogger.debug('Hive: Successfully inserted medical appointment');
      return id;
    } catch (e, stackTrace) {
      AppLogger.error('Hive: Error inserting medical appointment', error: e, stackTrace: stackTrace);
      rethrow;
    }
  }

  @override
  Future<List<Map<String, dynamic>>> getMedicalAppointments() async {
    return _medicalAppointments.toMap().entries.map((entry) {
      final map = Map<String, dynamic>.from(entry.value);
      if (!map.containsKey('id')) {
        map['id'] = entry.key;
      }
      // Ensure all values are properly typed. id en reminder_days blijven
      // int: het scherm vergelijkt reminder_days met 0/1/3/7 en geeft id als
      // int door aan cancelAppointmentReminder. Alles stringifyen brak beide.
      final cleanMap = <String, dynamic>{};
      map.forEach((key, value) {
        if (key == 'id' || key == 'reminder_days') {
          cleanMap[key] = _leesInt(value, 0);
        } else {
          cleanMap[key] = value?.toString() ?? value;
        }
      });
      return cleanMap;
    }).toList()
      ..sort((a, b) => (a['appointment_date'] as String).compareTo(b['appointment_date'] as String));
  }

  @override
  Future<List<Map<String, dynamic>>> getUpcomingAppointments() async {
    final today = DateTime.now().toIso8601String().split('T')[0];
    return _medicalAppointments.toMap().entries.where((entry) {
      return (entry.value['appointment_date'] as String).compareTo(today) >= 0;
    }).map((entry) {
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
    }).toList()
      ..sort((a, b) => (a['appointment_date'] as String).compareTo(b['appointment_date'] as String));
  }

  @override
  Future<int> updateMedicalAppointment(int id, Map<String, dynamic> data) async {
    // Ensure all values are properly typed for Hive (zie insert: reminder_days als int).
    final cleanData = <String, dynamic>{
      'id': id,
      'title': data['title']?.toString() ?? '',
      'doctor_name': data['doctor_name']?.toString() ?? '',
      'location': data['location']?.toString() ?? '',
      'appointment_date': data['appointment_date']?.toString() ?? '',
      'appointment_time': data['appointment_time']?.toString() ?? '',
      'notes': data['notes']?.toString() ?? '',
      'reminder_days': _leesInt(data['reminder_days'], 0),
      'reminder_enabled': data['reminder_enabled']?.toString() ?? '1',
      'created_at': data['created_at']?.toString() ?? DateTime.now().toIso8601String(),
    };
    await _medicalAppointments.put(id, cleanData);
    return 1;
  }

  @override
  Future<int> deleteMedicalAppointment(int id) async {
    await _medicalAppointments.delete(id);
    return 1;
  }
}
