part of 'notification_helper.dart';

mixin _NotificationCheckinsMixin on _NotificationBase {
  /// Toont direct een voorbeeld van de ochtend-herinnering, inclusief de
  /// "gisteren nog niet ingevuld"-regel wanneer die van toepassing is.
  /// Alleen bedoeld om de melding te beoordelen — plant niets in.
  Future<void> showCheckinPreview() async {
    if (kIsWeb) return;
    final gisteren = DateTime.now().subtract(const Duration(days: 1));
    final status = await CheckinStatus.voor(CheckinStatus.dateKey(gisteren));

    await showImmediateNotification(
      title: NotifStrings.checkinTitle(
          ochtend: true, gisterenGemist: !status.ochtend),
      body: NotifStrings.checkinBody(
          ochtend: true, gisterenGemist: !status.ochtend),
      payload: 'checkin:ochtend',
    );
  }


  /// Leest de instellingen en plant beide check-in herinneringen opnieuw.
  ///
  /// Wordt aangeroepen bij app-start, na het opslaan van Instellingen, en door
  /// de periodieke WorkManager-taak (Android kan alarms laten vallen na een
  /// tijd in Doze).
  ///
  /// Geeft null terug bij succes, of de fouttekst bij falen — zodat de
  /// aanroeper (Herplan-knop) de echte fout kan TONEN in plaats van dat hij
  /// onzichtbaar in de console verdwijnt. Elke herinnering staat in zijn
  /// eigen try/catch: als de ochtend faalt, wordt de avond alsnog gepland.
  Future<String?> rescheduleCheckinReminders() async {
    if (kIsWeb) return null;
    String? eersteFout;
    try {
      // Ook hier: dit pad loopt in de WorkManager-isolate, waar de tijdzone
      // nog niet gezet is. Zonder deze regel rekent hij in UTC of gooit hij.
      await _ensureTimeZoneInitialized();
      final settings = await db.getSettings() ?? <String, dynamic>{};

      final ochtendAan = NotificationHelper._asBool(settings[NotificationHelper._ochtendAanKey], true);
      final avondAan = NotificationHelper._asBool(settings[NotificationHelper._avondAanKey], true);
      final ochtendTijd =
          settings[NotificationHelper._ochtendKey]?.toString() ?? NotificationHelper.defaultOchtendTijd;
      final avondTijd = settings[NotificationHelper._avondKey]?.toString() ?? NotificationHelper.defaultAvondTijd;
      final bedtijdAan = NotificationHelper._asBool(settings[NotificationHelper._bedtijdAanKey], true);
      final bedtijdTijd =
          settings[NotificationHelper._bedtijdKey]?.toString() ?? NotificationHelper.defaultBedtijdTijd;

      if (ochtendAan) {
        try {
          await _scheduleCheckin(
            id: NotificationHelper._ochtendNotifId,
            tijd: ochtendTijd,
            ochtend: true,
          );
        } catch (e) {
          eersteFout ??= e.toString();
          AppLogger.error('Ochtendherinnering plannen mislukt', error: e);
        }
      } else {
        try {
          await _notifications.cancel(id: NotificationHelper._ochtendNotifId);
        } catch (e) {
          eersteFout ??= e.toString();
          AppLogger.error('Ochtendherinnering annuleren mislukt', error: e);
        }
      }

      if (avondAan) {
        try {
          await _scheduleCheckin(
            id: NotificationHelper._avondNotifId,
            tijd: avondTijd,
            ochtend: false,
          );
        } catch (e) {
          eersteFout ??= e.toString();
          AppLogger.error('Avondherinnering plannen mislukt', error: e);
        }
      } else {
        try {
          await _notifications.cancel(id: NotificationHelper._avondNotifId);
        } catch (e) {
          eersteFout ??= e.toString();
          AppLogger.error('Avondherinnering annuleren mislukt', error: e);
        }
      }

      if (bedtijdAan) {
        try {
          await _scheduleBedtijd(tijd: bedtijdTijd);
        } catch (e) {
          eersteFout ??= e.toString();
          AppLogger.error('Bedtijdherinnering plannen mislukt', error: e);
        }
      } else {
        try {
          await _notifications.cancel(id: NotificationHelper._bedtijdNotifId);
        } catch (e) {
          eersteFout ??= e.toString();
          AppLogger.error('Bedtijdherinnering annuleren mislukt', error: e);
        }
      }

      AppLogger.info(
          'Check-in herinneringen gepland: ochtend=$ochtendAan@$ochtendTijd, avond=$avondAan@$avondTijd, bedtijd=$bedtijdAan@$bedtijdTijd');
    } catch (e) {
      eersteFout ??= e.toString();
      AppLogger.error('Check-in herinneringen plannen mislukt', error: e);
    }
    return eersteFout;
  }


  /// Plant (of annuleert) de herinnering om een nieuwe backup te maken.
  /// Eenmalige notificatie; wordt bij elke app-start en na elke geslaagde
  /// backup opnieuw ingepland via [rescheduleBackupReminder].
  Future<void> rescheduleBackupReminder() async {
    if (kIsWeb) return;
    try {
      await _ensureTimeZoneInitialized();
      final settings = await db.getSettings() ?? <String, dynamic>{};
      final aan = NotificationHelper._asBool(settings[NotificationHelper.backupReminderAanKey], true);
      await _notifications.cancel(id: NotificationHelper._backupReminderNotifId);
      if (!aan) return;

      final lastRaw = settings[BackupService.lastBackupAtKey]?.toString();
      final laatste = lastRaw == null ? null : DateTime.tryParse(lastRaw);
      final next = NotificationHelper.volgendeBackupHerinnering(DateTime.now(), laatste);

      const iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: false,
        presentSound: true,
      );
      final androidDetails = AndroidNotificationDetails(
        'backup_reminder',
        NotifStrings.backupReminder,
        channelDescription: NotifStrings.backupReminderDesc,
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        showWhen: true,
      );
      final scheduled = tz.TZDateTime.from(next, tz.local);
      await _notifications.zonedSchedule(
        id: NotificationHelper._backupReminderNotifId,
        title: NotifStrings.backupReminderTitle,
        body: NotifStrings.backupReminderBody,
        scheduledDate: scheduled,
        notificationDetails: NotificationDetails(android: androidDetails, iOS: iosDetails),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: 'backup:herinnering',
      );
      AppLogger.info('Backup-herinnering gepland op $scheduled');
    } catch (e, stackTrace) {
      AppLogger.error('Backup-herinnering plannen mislukt',
          error: e, stackTrace: stackTrace);
    }
  }

  /// Plant een wekelijkse notificatie (zondag 20:00) die het rapport opent.
  /// Staat de instelling uit, dan wordt de melding geannuleerd.
  Future<void> rescheduleWeekDigest() async {
    if (kIsWeb) return;
    try {
      await _ensureTimeZoneInitialized();
      final settings = await db.getSettings() ?? <String, dynamic>{};
      final aan = NotificationHelper._asBool(settings[NotificationHelper.weekDigestAanKey], true);
      if (!aan) {
        await _notifications.cancel(id: NotificationHelper._weekDigestNotifId);
        return;
      }
      final tijd = settings[NotificationHelper.weekDigestTijdKey]?.toString() ?? NotificationHelper.defaultWeekDigestTijd;
      final parts = tijd.split(':');
      final hour = int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 20;
      final minute = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0;

      final now = tz.TZDateTime.now(tz.local);
      var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
      // Eerstvolgende zondag 20:00 (of vandaag, als het zondag is en nog niet 20:00).
      while (scheduled.weekday != DateTime.sunday || !scheduled.isAfter(now)) {
        scheduled = scheduled.add(const Duration(days: 1));
      }

      const iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: false,
        presentSound: true,
      );
      final androidDetails = AndroidNotificationDetails(
        'weekly_digest',
        NotifStrings.weekDigest,
        channelDescription: NotifStrings.weekDigestDesc,
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        showWhen: true,
      );

      await _notifications.cancel(id: NotificationHelper._weekDigestNotifId);
      await _notifications.zonedSchedule(
        id: NotificationHelper._weekDigestNotifId,
        title: NotifStrings.weekDigestTitle,
        body: NotifStrings.weekDigestBody,
        scheduledDate: scheduled,
        notificationDetails: NotificationDetails(android: androidDetails, iOS: iosDetails),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        payload: 'digest:week',
      );
      AppLogger.info('Weekoverzicht gepland op $scheduled');
    } catch (e, stackTrace) {
      AppLogger.error('Weekoverzicht plannen mislukt', error: e, stackTrace: stackTrace);
    }
  }

  Future<void> _scheduleCheckin({
    required int id,
    required String tijd,
    required bool ochtend,
  }) async {
    final parts = tijd.split(':');
    final hour = int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? (ochtend ? 8 : 21);
    final minute = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0;

    // Was de check-in van GISTEREN nog niet (volledig) ingevuld? Dan krijgt de
    // melding een extra waarschuwingsregel. Dit wordt bij ELKE herplanning
    // opnieuw bepaald, zodat WorkManager het oordeel ververst zonder dat er een
    // achtergrondtaak met eigen DB-toegang nodig is.
    final gisteren = DateTime.now().subtract(const Duration(days: 1));
    final status = await CheckinStatus.voor(CheckinStatus.dateKey(gisteren));
    final gisterenGemist = ochtend ? !status.ochtend : !status.avond;

    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    // Al vandaag ingevuld? Dan komt er vandaag geen herinnering meer —
    // de volgende is die van morgen (de eerstvolgende keer dat dit wordt
    // hergepland, wel weer met een check voor 'morgen').
    final vandaag = await CheckinStatus.voor(CheckinStatus.dateKey(now));
    final vandaagGedaan = ochtend ? vandaag.ochtend : vandaag.avond;
    final skipTodayWithOneShot = vandaagGedaan && !scheduled.isBefore(now);
    if (scheduled.isBefore(now) || vandaagGedaan) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    final androidDetails = AndroidNotificationDetails(
      'checkin_reminders',
      NotifStrings.checkinReminders,
      channelDescription: NotifStrings.checkinRemindersDesc,
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      enableVibration: true,
      playSound: true,
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    // Zelfde aanpak als de medicatie-planning: vraag het native kanaal of
    // exacte alarms mogen, en zak anders terug naar inexact — een melding die
    // iets later komt is beter dan een die niet komt. In een eigen try/catch:
    // als deze vraag zelf gooit (sommige toestellen), mag dat nooit de hele
    // planning afbreken.
    bool canScheduleExact = false;
    try {
      final androidImpl =
          _notifications.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      canScheduleExact =
          await androidImpl?.canScheduleExactNotifications() ?? false;
    } catch (e) {
      AppLogger.error('Exact-alarm check mislukt, val terug op inexact',
          error: e);
    }

    await _notifications.cancel(id: id);
    await _notifications.zonedSchedule(
      id: id,
      title: NotifStrings.checkinTitle(ochtend: ochtend, gisterenGemist: gisterenGemist),
      body: NotifStrings.checkinBody(ochtend: ochtend, gisterenGemist: gisterenGemist),
      scheduledDate: scheduled,
      notificationDetails: NotificationDetails(android: androidDetails, iOS: iosDetails),
      androidScheduleMode: canScheduleExact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      // `DateTimeComponents.time` negeert de datum van morgen en vuurt vandaag
      // alsnog. Plan daarom bij een al ingevulde dag een one-shot voor morgen.
      matchDateTimeComponents:
          skipTodayWithOneShot ? null : DateTimeComponents.time,
      payload: ochtend ? 'checkin:ochtend' : 'checkin:avond',
    );

    AppLogger.info(
        'Check-in herinnering gepland: ${ochtend ? 'ochtend' : 'avond'} om $tijd '
        '(gisterenGemist=$gisterenGemist, oneShotMorgen=$skipTodayWithOneShot)');
  }

  Future<void> _scheduleBedtijd({required String tijd}) async {
    final parts = tijd.split(':');
    final hour =
        int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 18;
    final minute =
        int.tryParse(parts.length > 1 ? parts[1] : '') ?? 30;

    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    final vandaagGedaan =
        await CheckinStatus.heeftBedtijd(CheckinStatus.dateKey(now));
    final skipTodayWithOneShot = vandaagGedaan && !scheduled.isBefore(now);
    if (scheduled.isBefore(now) || vandaagGedaan) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    final androidDetails = AndroidNotificationDetails(
      'checkin_reminders',
      NotifStrings.checkinReminders,
      channelDescription: NotifStrings.bedtimeQuestionDesc,
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      enableVibration: true,
      playSound: true,
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    bool canScheduleExact = false;
    try {
      final androidImpl =
          _notifications.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      canScheduleExact =
          await androidImpl?.canScheduleExactNotifications() ?? false;
    } catch (e) {
      AppLogger.error('Exact-alarm check mislukt voor bedtijdvraag', error: e);
    }

    await _notifications.cancel(id: NotificationHelper._bedtijdNotifId);
    await _notifications.zonedSchedule(
      id: NotificationHelper._bedtijdNotifId,
      title: NotifStrings.bedtimeTitle,
      body: NotifStrings.bedtimeBody,
      scheduledDate: scheduled,
      notificationDetails: NotificationDetails(android: androidDetails, iOS: iosDetails),
      androidScheduleMode: canScheduleExact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents:
          skipTodayWithOneShot ? null : DateTimeComponents.time,
      payload: 'bedtijd:avond',
    );

    AppLogger.info(
        'Bedtijdherinnering gepland om $tijd '
        '(vandaagGedaan=$vandaagGedaan, oneShotMorgen=$skipTodayWithOneShot)');
  }

}
