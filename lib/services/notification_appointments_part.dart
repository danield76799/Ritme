part of 'notification_helper.dart';

mixin _NotificationAppointmentsMixin on _NotificationBase {
  /// Plant een afspraakherinnering, of geeft terug waarom dat niet kon.
  ///
  /// Geeft null terug bij succes, 'verleden' als het moment al voorbij is,
  /// anders de fouttekst. De aanroeper toont dit (stil wegvallen was de bug).
  Future<String?> scheduleAppointmentReminder({
    required int appointmentId,
    required String title,
    required String doctorName,
    required String appointmentDate,
    required String appointmentTime,
    required int reminderDays,
  }) async {
    if (kIsWeb) return null;
    if (reminderDays <= 0) return null;

    try {
      final dateParts = appointmentDate.split('-');
      final day = int.parse(dateParts[0]);
      final month = int.parse(dateParts[1]);
      final year = int.parse(dateParts[2]);
      
      int hour = 9, minute = 0;
      if (appointmentTime.isNotEmpty) {
        final timeParts = appointmentTime.split(':');
        hour = int.parse(timeParts[0]);
        minute = int.parse(timeParts[1]);
      }

      final appointmentDateTime = tz.TZDateTime(
        tz.local,
        year,
        month,
        day,
        hour,
        minute,
      );
      
      final reminderDateTime = appointmentDateTime.subtract(Duration(days: reminderDays));
      
      final now = tz.TZDateTime.now(tz.local);
      if (reminderDateTime.isBefore(now)) {
        debugPrint('Appointment reminder time has passed, skipping');
        return 'verleden';
      }

      // Eigen ID-range (1000-9999): medicatie zit op 10000+ en check-ins op
      // 900001/900002. De oude formule ((id*100)%100000) kon met medicatie
      // botsen, waardoor herinneringen elkaar overschreven.
      final notificationId = (appointmentId % 9000) + 1000;

      final androidDetails = AndroidNotificationDetails(
        'appointment_reminders',
        NotifStrings.appointmentReminders,
        channelDescription: NotifStrings.appointmentRemindersDesc,
        importance: Importance.high,
        priority: Priority.high,
        showWhen: true,
        enableVibration: true,
        playSound: true,
        actions: [
          AndroidNotificationAction(
            'open',
            NotifStrings.open,
            showsUserInterface: false,
          ),
        ],
      );

      const iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        categoryIdentifier: 'appointment',
      );

      final details = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      // Exacte alarms mogen niet altijd (Android 12+): check het eerst en
      // zak terug op inexact. Hardcoded exact gooide een SecurityException
      // die hieronder stil werd weggeslikt — geen herinnering, geen melding.
      bool canScheduleExact = false;
      try {
        final androidImpl =
            _notifications.resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        canScheduleExact =
            await androidImpl?.canScheduleExactNotifications() ?? false;
      } catch (e) {
        debugPrint('Afspraak exact-alarm check mislukt, val terug op inexact: $e');
      }

      await _notifications.cancel(id: notificationId);
      await _notifications.zonedSchedule(
        id: notificationId,
        title: NotifStrings.appointmentReminder,
        body: NotifStrings.appointmentBody(title, doctorName, reminderDays),
        scheduledDate: reminderDateTime,
        notificationDetails: details,
        androidScheduleMode: canScheduleExact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        payload: 'appointment:$appointmentId',
      );
      debugPrint('Afspraak herinnering gepland voor $title op $reminderDateTime');
      return null;
    } catch (e) {
      debugPrint('Afspraak herinnering error: $e');
      return e.toString();
    }
  }

  /// Plant alle afspraakherinneringen opnieuw (na cancelAll bij opstart:
  /// die wist ook de afspraken, en niets plande ze terug — daardoor kwamen
  /// ze nooit, hoe vaak je de app ook opende).
  Future<int> rescheduleAppointmentReminders() async {
    if (kIsWeb) return 0;
    var aantal = 0;
    try {
      final afspraken = await db.getMedicalAppointments();
      for (final a in afspraken) {
        try {
          final idRaw = a['id'];
          final id = idRaw is int ? idRaw : int.tryParse(idRaw?.toString() ?? '');
          if (id == null) continue;
          final dagenRaw = a['reminder_days'];
          final dagen = dagenRaw is int
              ? dagenRaw
              : int.tryParse(dagenRaw?.toString() ?? '') ?? 0;
          if (dagen <= 0) continue;
          final fout = await scheduleAppointmentReminder(
            appointmentId: id,
            title: a['title']?.toString() ?? '',
            doctorName: a['doctor_name']?.toString() ?? '',
            appointmentDate: a['appointment_date']?.toString() ?? '',
            appointmentTime: a['appointment_time']?.toString() ?? '',
            reminderDays: dagen,
          );
          if (fout == null) aantal++;
        } catch (e) {
          debugPrint('Afspraak herplannen overgeslagen: $e');
        }
      }
    } catch (e) {
      debugPrint('Afspraken herplannen mislukt: $e');
    }
    return aantal;
  }

  Future<void> cancelAppointmentReminder(int appointmentId) async {
    if (kIsWeb) return;
    try {
      final notificationId = (appointmentId % 9000) + 1000;
      await _notifications.cancel(id: notificationId);
      debugPrint('Afspraak herinnering geannuleerd');
    } catch (e) {
      debugPrint('Afspraak herinnering annulering error: $e');
    }
  }

}
