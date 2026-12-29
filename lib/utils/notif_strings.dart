import 'dart:ui';

/// Locale-aware strings for notifications and background services that have
/// no BuildContext. Reads the platform locale directly.
class NotifStrings {
  static bool get _nl =>
      PlatformDispatcher.instance.locale.languageCode.toLowerCase() == 'nl';

  static String get medication => _nl ? 'Medicatie' : 'Medication';
  static String get medicationReminders =>
      _nl ? 'Medicatie Herinneringen' : 'Medication Reminders';
  static String get medicationRemindersDesc =>
      _nl ? 'Herinneringen voor medicatie inname' : 'Reminders for medication intake';
  static String get medicationReminder =>
      _nl ? 'Medicatie herinnering' : 'Medication reminder';
  static String get taken => _nl ? '✅ Ingenomen' : '✅ Taken';
  static String get skip => _nl ? '⏭ Sla over' : '⏭ Skip';
  static String get snooze => _nl ? '⏳ Snooze (15m)' : '⏳ Snooze (15m)';
  static String get open => _nl ? 'Openen' : 'Open';
  static String get medicationReminderShort => _nl ? '💊 Herinnering' : '💊 Reminder';
  static String get dailyReminders => _nl ? 'Dagelijkse Herinneringen' : 'Daily Reminders';
  static String get dailyRemindersDesc => _nl ? 'Dagelijkse herinneringen voor ritualen' : 'Daily reminders for rituals';
  static String get immediateNotifications =>
      _nl ? 'Directe Notificaties' : 'Immediate Notifications';
  static String get immediateNotificationsDesc =>
      _nl ? 'Direct getoonde notificaties' : 'Immediately shown notifications';
  static String get testNotification => _nl ? '🧪 Test Notificatie' : '🧪 Test Notification';
  static String get testNotificationBody => _nl ? 'Als je dit ziet, werken notificaties!' : 'If you see this, notifications work!';
  static String testNotificationScheduledBody(String time) => _nl
      ? 'Dit is je test notificatie om $time'
      : 'This is your test notification at $time';
  static String get testNotifications => _nl ? 'Test Notificaties' : 'Test Notifications';
  static String get testNotificationsDesc => _nl ? 'Test notificaties voor verifieren van instellingen' : 'Test notifications for verifying settings';
  static String get backupSubject => 'Ritme Backup';
  static String get backupText => _nl ? 'Hier is mijn Ritme app backup. Bewaar deze veilig!' : 'Here is my Ritme app backup. Keep it safe!';

  static List<String> get dayNames => _nl
      ? ['ma', 'di', 'wo', 'do', 'vr', 'za', 'zo']
      : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  static String get appointmentReminders =>
      _nl ? 'Afspraak herinneringen' : 'Appointment Reminders';
  static String get appointmentRemindersDesc =>
      _nl ? 'Herinneringen voor medische afspraken' : 'Reminders for medical appointments';
  static String get backupReminder => _nl ? 'Backup-herinnering' : 'Backup reminder';
  static String get backupReminderDesc =>
      _nl ? 'Herinnering om je backup te vernieuwen' : 'Reminder to refresh your backup';
  static String get backupReminderTitle =>
      _nl ? '\u{1F4BE} Tijd voor een backup' : '\u{1F4BE} Time for a backup';
  static String get backupReminderBody =>
      _nl
          ? 'Het is twee weken geleden. Maak een verse backup zodat je gegevens veilig zijn.'
          : 'It has been two weeks. Make a fresh backup to keep your data safe.';

  static String get weekDigest => _nl ? 'Weekoverzicht' : 'Weekly summary';
  static String get weekDigestDesc =>
      _nl ? 'Elke zondagavond een samenvatting van je week'
          : 'A summary of your week every Sunday evening';
  static String get weekDigestTitle =>
      _nl ? '\u{1F4CA} Je week in een oogopslag' : '\u{1F4CA} Your week at a glance';
  static String get weekDigestBody =>
      _nl
          ? 'Bekijk hoe je week was: stemming, slaap en medicatie. Tik om het rapport te openen.'
          : 'See how your week went: mood, sleep and medication. Tap to open the report.';
  static String get appointmentReminder =>
      _nl ? '📅 Afspraak herinnering' : '📅 Appointment reminder';

  // --- Check-in herinneringen -------------------------------------------------

  static String get checkinReminders =>
      _nl ? 'Check-in herinneringen' : 'Check-in reminders';
  static String get checkinRemindersDesc => _nl
      ? 'Herinneringen voor de ochtend- en avond check-in'
      : 'Reminders for the morning and evening check-in';

  static String get checkinMorningTitle =>
      _nl ? '☀️ Ochtend check-in' : '☀️ Morning check-in';
  static String get checkinMorningBody => _nl
      ? 'Goedemorgen — vul je ochtend check-in in.'
      : 'Good morning — fill in your morning check-in.';

  static String get checkinEveningTitle =>
      _nl ? '🌙 Avond check-in' : '🌙 Evening check-in';
  static String get checkinEveningBody => _nl
      ? 'Vul je avond check-in in.'
      : 'Fill in your evening check-in.';

  // --- Bedtijdvraag -----------------------------------------------------------

  static String get bedtimeQuestion => _nl ? 'Bedtijdvraag' : 'Bedtime prompt';
  static String get bedtimeQuestionDesc => _nl
      ? 'Vraag in de avond hoe laat je gaat slapen'
      : 'Evening prompt for your bedtime';
  static String get bedtimeTitle =>
      _nl ? '🌙 Hoe laat ga je slapen?' : '🌙 What time are you going to sleep?';
  static String get bedtimeBody => _nl
      ? 'Plan je bedtijd voor vanavond. Tik om het in te vullen.'
      : 'Plan your bedtime for tonight. Tap to fill it in.';

  /// Toegevoegd aan de gewone tekst wanneer de dag ervoor niet volledig is
  /// ingevuld. Bewust als extra regel i.p.v. een losse melding: de gebruiker
  /// krijgt één herinnering, met de context erbij.
  static String get checkinMissedSuffix => _nl
      ? '\n\n⚠️ De check-in van gisteren is nog niet ingevuld.'
      : '\n\n⚠️ Yesterday\'s check-in has not been filled in yet.';

  /// Volledige titel/body voor een check-in herinnering.
  static String checkinTitle({required bool ochtend, required bool gisterenGemist}) =>
      gisterenGemist
          ? (ochtend ? checkinMorningTitle : checkinEveningTitle)
          : (ochtend ? checkinMorningTitle : checkinEveningTitle);

  static String checkinBody({required bool ochtend, required bool gisterenGemist}) {
    final base = ochtend ? checkinMorningBody : checkinEveningBody;
    return gisterenGemist ? '$base$checkinMissedSuffix' : base;
  }

  static String timeToTakeMedication(String daysStr) => _nl
      ? 'Tijd om je medicatie in te nemen! ($daysStr)'
      : 'Time to take your medication! ($daysStr)';

  static String timeToTakeMedicationSnoozed() => _nl
      ? 'Tijd om je medicatie in te nemen! (Snoozed)'
      : 'Time to take your medication! (Snoozed)';

  static String appointmentBody(String title, String doctorName, int days) {
    final daysStr = days == 1
        ? (_nl ? '1 dag' : '1 day')
        : (_nl ? '$days dagen' : '$days days');
    final withDoctor = doctorName.isNotEmpty
        ? (_nl ? ' met $doctorName' : ' with $doctorName')
        : '';
    return _nl
        ? '$title$withDoctor over $daysStr'
        : '$title$withDoctor in $daysStr';
  }

  // Bipolar alert service
  static String get sleepWarning => _nl ? '⚠️ Slaapwaarschuwing' : '⚠️ Sleep warning';
  static String get lessSleep => _nl ? '💤 Minder slaap' : '💤 Less sleep';
  static String get muchSleep => _nl ? '🔵 Veel slaap' : '🔵 Much sleep';

  static String sleepWarningBody(double last, String dev, double baseline) => _nl
      ? 'Je sliep ${last.toStringAsFixed(1)}u — dat is $dev% minder dan je gemiddelde van ${baseline.toStringAsFixed(1)}u. Verminderde slaap is een belangrijk voorteken van manie.'
      : 'You slept ${last.toStringAsFixed(1)}h — that is $dev% less than your average of ${baseline.toStringAsFixed(1)}h. Reduced sleep is an important early sign of mania.';

  static String lessSleepBody(double last, String dev) => _nl
      ? 'Je sliep ${last.toStringAsFixed(1)}u, $dev% onder je gemiddelde. Houd je stemming extra in de gaten vandaag.'
      : 'You slept ${last.toStringAsFixed(1)}h, $dev% below your average. Keep an extra eye on your mood today.';

  static String muchSleepBody(double last, double baseline) => _nl
      ? 'Je sliep ${last.toStringAsFixed(1)}u — veel meer dan normaal (${baseline.toStringAsFixed(1)}u). Dit kan een teken zijn van depressie.'
      : 'You slept ${last.toStringAsFixed(1)}h — much more than usual (${baseline.toStringAsFixed(1)}h). This can be a sign of depression.';

  static String get srtDropped => _nl
      ? 'Je dagelijkse ritme (SRT score) is gedaald. Sociale ritme verstoring kan episodes uitlokken. Probeer je vaste tijden weer op te pakken.'
      : 'Your daily rhythm (SRT score) has dropped. Social rhythm disruption can trigger episodes. Try to pick up your regular times again.';

  static String warningCount3Days(int total, bool urgent) {
    if (_nl) {
      return urgent
          ? 'Je hebt in 3 dagen $total voortekenen gerapporteerd. Overweeg je crisisplan te raadplegen.'
          : 'Je rapporteert $total voortekenen in 3 dagen. Blijf monitoren.';
    }
    return urgent
        ? 'You have reported $total early warning signs in 3 days. Consider consulting your crisis plan.'
        : 'You are reporting $total early warning signs in 3 days. Keep monitoring.';
  }
}
