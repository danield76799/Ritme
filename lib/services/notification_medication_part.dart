part of 'notification_helper.dart';

mixin _NotificationMedicationMixin on _NotificationBase {
  /// reminders first to prevent duplicates from multiple app launches.
  Future<int> rescheduleAllMedicationReminders() async {
    if (kIsWeb) return 0;

    try {
      await ensureInitialized();
      // De tijdsberekeningen hieronder gebruiken tz.local; in een verse
      // isolate (WorkManager) is die nog niet gezet.
      await _ensureTimeZoneInitialized();

      // CRITICAL: Clean up orphaned/duplicate DB schedules and cancel ALL
      // existing local notifications before rescheduling. This prevents stale
      // reminders from deleted/disabled medications from reappearing.
      await db.cleanupMedicationSchedulesAndCancelNotifications();
      await cancelAllReminders();
      
      final configs = await db.getMedicationConfigs();
      final schedules = NotificationHelper.remindableSchedules(configs, await db.getMedicationSchedules());

      int rescheduled = 0;
      for (final schedule in schedules) {
        final enabledStr = schedule['enabled']?.toString() ?? '0';
        final enabled = enabledStr == '1' || enabledStr.toLowerCase() == 'true';
        if (!enabled) continue;

        final idRaw = schedule['id'];
        final medicationIdRaw = schedule['medication_id'];
        final reminderTime = schedule['reminder_time']?.toString();
        final daysOfWeekRaw = schedule['days_of_week']?.toString();

        final id = idRaw is int ? idRaw : int.tryParse(idRaw.toString());
        final medicationId = medicationIdRaw is int ? medicationIdRaw : int.tryParse(medicationIdRaw.toString());
        if (id == null || medicationId == null || reminderTime == null) continue;

        // NotificationHelper.remindableSchedules() heeft dit al gegarandeerd; deze lookup kan niet meer missen.
        final config = configs.firstWhere(
          (c) {
            final cid = c['id'];
            final cvalue = cid is int ? cid : int.tryParse(cid.toString());
            return cvalue == medicationId;
          },
          orElse: () => <String, dynamic>{},
        );
        final name = config['naam']?.toString() ?? NotifStrings.medication;
        final days = daysOfWeekRaw?.split(',').map((s) => int.tryParse(s.trim())).whereType<int>().toList() ??
            [1, 2, 3, 4, 5, 6, 7];

        await scheduleMedicationReminder(
          medicationId: medicationId,
          medicationName: name,
          time: reminderTime,
          days: days,
        );
        rescheduled++;
      }

      AppLogger.info('Rescheduled $rescheduled medication reminders');
      // De check-in herinneringen worden hier — en niet bij de aanroeper —
      // gepland, omdat de cancelAllReminders() hierboven ALLE notificaties wist.
      // Alles wat vóór die aanroep is gepland, verdwijnt weer. Door dit hier te
      // doen kan geen enkele aanroeper de volgorde nog verkeerd hebben.
      //
      // In een EIGEN try/catch: een fout hierin mag de medicatie-herinneringen
      // niet als mislukt laten gelden — die zijn op dit punt al gepland.
      try {
        await rescheduleCheckinReminders();
      } catch (e, stackTrace) {
        AppLogger.error('Check-in herinneringen plannen mislukt (medicatie is wel gepland)',
            error: e, stackTrace: stackTrace);
      }
      try {
        await rescheduleWeekDigest();
      } catch (e, stackTrace) {
        AppLogger.error('Weekoverzicht plannen mislukt', error: e, stackTrace: stackTrace);
      }
      try {
        await rescheduleBackupReminder();
      } catch (e, stackTrace) {
        AppLogger.error('Backup-herinnering plannen mislukt',
            error: e, stackTrace: stackTrace);
      }
      // Afspraken idem: cancelAllReminders() hierboven wiste ook die, en
      // niets plande ze terug. Elke app-start veegde zo alle
      // afspraakherinneringen weg. Eigen try/catch om dezelfde reden.
      try {
        final afspraken = await rescheduleAppointmentReminders();
        AppLogger.info('Afspraakherinneringen herplant: $afspraken');
      } catch (e, stackTrace) {
        AppLogger.error('Afspraakherinneringen plannen mislukt',
            error: e, stackTrace: stackTrace);
      }
      return rescheduled;
    } catch (e, stackTrace) {
      AppLogger.error('Failed to reschedule medication reminders', error: e, stackTrace: stackTrace);
      return 0;
    }
  }


  /// Schedule medication reminder with optional days-of-week filter
  Future<void> scheduleMedicationReminder({
    // Medicatie-config-id (medication_id), GEEN schedule-id: deze id bepaalt
    // de payload, de notificatie-id en _medHandledToday. Die vergelijken alle
    // drie met medication_intakes.medication_id. De schedule-box heeft een
    // eigen sleutelreeks — met de schedule-id matchte _medHandledToday nooit
    // en pingte de herinnering ook na afvinken (herplanning-pad).
    required int medicationId,
    required String medicationName,
    required String time,
    List<int> days = const [1, 2, 3, 4, 5, 6, 7],
  }) async {
    if (kIsWeb) return;

    try {
      await _ensureTimeZoneInitialized();
      final parts = time.split(':');
      final hour = int.parse(parts[0]);
      final minute = int.parse(parts[1]);
      final now = tz.TZDateTime.now(tz.local);
      final localTzName = now.timeZoneName;
      AppLogger.info('Scheduling $medicationName for ${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')} (device tz=$localTzName, offset=${now.timeZoneOffset})');

      final dayNames = NotifStrings.dayNames;
      final daysStr = days.map((d) => dayNames[d - 1]).join(', ');

      final androidDetails = AndroidNotificationDetails(
        'medication_reminders',
        NotifStrings.medicationReminders,
        channelDescription: NotifStrings.medicationRemindersDesc,
        importance: Importance.max,
        priority: Priority.max,
        showWhen: true,
        enableVibration: true,
        playSound: true,
        category: AndroidNotificationCategory.reminder,
        visibility: NotificationVisibility.public,
        fullScreenIntent: true,
        ticker: NotifStrings.medicationReminder,
        actions: [
          AndroidNotificationAction('taken', NotifStrings.taken),
          AndroidNotificationAction('skip', NotifStrings.skip),
          AndroidNotificationAction('snooze', NotifStrings.snooze),
        ],
      );
      const iosDetails = DarwinNotificationDetails(
        presentAlert: true, presentBadge: true, presentSound: true,
        interruptionLevel: InterruptionLevel.timeSensitive,
      );
      final details = NotificationDetails(android: androidDetails, iOS: iosDetails);

      // Use unique ID to avoid collisions — add 10_000 offset
      final notificationId = (medicationId % 90000) + 10000;
      final snoozeNotificationId = 5000000 + (medicationId % 400000);

      // Cancel any prior version of this notification (incl. pending snooze) first
      await _notifications.cancel(id: notificationId);
      await _notifications.cancel(id: snoozeNotificationId);

      // Check exact alarm permission, but ALWAYS schedule — fallback to inexact
      final androidImpl = _notifications.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final canScheduleExact = await androidImpl?.canScheduleExactNotifications() ?? false;

      // Heeft de gebruiker dit medicijn vandaag al ingenomen of afgevinkt?
      // Dan geen herinnering meer vandaag.
      final medHandled = await _medHandledToday(medicationId);
      final todayAt = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
      // Alleen relevant als de dosis van vandaag nog moet komen (of op exact
      // dit moment valt). Is de tijd al voorbij, dan vuurt de dagelijkse reeks
      // vandaag sowieso niet.
      final handledBeforeTodayDose = medHandled && !todayAt.isBefore(now);

      if (days.length == 7) {
        if (handledBeforeTodayDose) {
          // `DateTimeComponents.time` herhaalt op tijd en negeert de datum:
          // een scheduledDate van morgen vuurt vandaag alsnog. Plan daarom
          // alleen de eerstvolgende dosis (morgen) als one-shot; de volgende
          // herplanning (app-start of WorkManager) zet de dagelijkse reeks
          // daarna weer op.
          final tomorrow = todayAt.add(const Duration(days: 1));
          await _notifications.zonedSchedule(
            id: notificationId,
            title: '💊 $medicationName',
            body: NotifStrings.timeToTakeMedication(daysStr),
            scheduledDate: tomorrow,
            notificationDetails: details,
            androidScheduleMode: canScheduleExact
                ? AndroidScheduleMode.exactAllowWhileIdle
                : AndroidScheduleMode.inexactAllowWhileIdle,
            payload: 'medication:$medicationId',
          );
          AppLogger.info('Medication reminder scheduled (one-shot tomorrow, today handled): $medicationName at $tomorrow (id=$notificationId, exact=$canScheduleExact)');
          return;
        }

        // Every day — use daily repeating schedule.
        var scheduledDate = todayAt;
        if (!scheduledDate.isAfter(now)) {
          scheduledDate = scheduledDate.add(const Duration(days: 1));
        }

        await _notifications.zonedSchedule(
          id: notificationId,
          title: '💊 $medicationName',
          body: NotifStrings.timeToTakeMedication(daysStr),
          scheduledDate: scheduledDate,
          notificationDetails: details,
          androidScheduleMode: canScheduleExact
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle,
          payload: 'medication:$medicationId',
          matchDateTimeComponents: DateTimeComponents.time,
        );
        AppLogger.info('Medication reminder scheduled (daily): $medicationName at $scheduledDate (id=$notificationId, exact=$canScheduleExact)');
      } else {
        // Specifieke dagen — schedule each day of the week separately.
        // ISO weekday: Monday=1, Sunday=7
        // tz.TZDateTime: weekday: Monday=1, Sunday=7 (same as ISO)
        for (final dayOfWeek in days) {
          final dayNotificationId = notificationId * 10 + dayOfWeek;
          await _notifications.cancel(id: dayNotificationId);

          // De occurrence van vandaag overslaan als de dosis al is
          // afgevinkt. Niet alleen de datum opschuiven: de plugin berekent
          // bij dayOfWeekAndTime opnieuw de eerstvolgende occurrence en
          // zou vandaag alsnog kiezen.
          if (dayOfWeek == now.weekday && handledBeforeTodayDose) {
            continue;
          }

          final scheduledDate = _nextWeekday(now, dayOfWeek, hour, minute);

          await _notifications.zonedSchedule(
            id: dayNotificationId,
            title: '💊 $medicationName',
            body: NotifStrings.timeToTakeMedication(daysStr),
            scheduledDate: scheduledDate,
            notificationDetails: details,
            androidScheduleMode: canScheduleExact
                ? AndroidScheduleMode.exactAllowWhileIdle
                : AndroidScheduleMode.inexactAllowWhileIdle,
            payload: 'medication:$medicationId',
            matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          );
          AppLogger.info('Medication reminder scheduled (day $dayOfWeek): $medicationName at $scheduledDate (id=$dayNotificationId, exact=$canScheduleExact)');
        }
      }
    } catch (e) {
      AppLogger.error('Medication scheduling error for $medicationName', error: e);
    }
  }

  /// Heeft de gebruiker dit medicijn vandaag al afgevinkt (ingenomen of
  /// expliciet overgeslagen)? Elke rij in medication_intakes voor vandaag
  /// betekent "gebruiker heeft actie genomen" → geen reminder meer vandaag.
  Future<bool> _medHandledToday(int medicationId) async {
    try {
      final today = CheckinStatus.dateKey(DateTime.now());
      final intakes = await db.getMedicationIntake(today);
      for (final row in intakes) {
        final rawId = row['medication_id'];
        final id = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
        if (id == medicationId) return true;
      }
      return false;
    } catch (e, stackTrace) {
      // Bij een leesfout de reminder liever wél tonen dan stilzwijgend weglaten,
      // maar log wel zodat een achtergrond-isolate fout zichtbaar blijft.
      AppLogger.warning('_medHandledToday kon inname niet lezen voor id=$medicationId: $e',
          stackTrace: stackTrace);
      return false;
    }
  }

  /// Calculate the next occurrence of a specific weekday at the given time.
  /// weekday: Monday=1, Sunday=7 (ISO standard)
  tz.TZDateTime _nextWeekday(tz.TZDateTime now, int weekday, int hour, int minute) {
    var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    final currentWeekday = now.weekday;
    var daysToAdd = weekday - currentWeekday;
    if (daysToAdd < 0) daysToAdd += 7;
    if (daysToAdd == 0 && scheduled.isBefore(now)) {
      daysToAdd = 7;
    }
    scheduled = scheduled.add(Duration(days: daysToAdd));
    return scheduled;
  }
  Future<void> cancelMedicationReminder(int id) async {
    if (kIsWeb) return;
    try {
      final notificationId = (id % 90000) + 10000;
      final snoozeNotificationId = 5000000 + (id % 400000);
      await _notifications.cancel(id: notificationId);
      await _notifications.cancel(id: snoozeNotificationId);
      // Also cancel per-day-of-week variants (id*10 + dayOfWeek)
      for (var dayOfWeek = 1; dayOfWeek <= 7; dayOfWeek++) {
        await _notifications.cancel(id: notificationId * 10 + dayOfWeek);
      }
      AppLogger.info('Medication reminder cancelled: $id (notificationId=$notificationId)');
    } catch (e) {
      AppLogger.error('Cancel medication error for id=$id', error: e);
    }
  }

}
