import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../utils/notif_strings.dart';
import '../utils/checkin_status.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:intl/intl.dart';
import '../service_locator.dart';
import '../utils/logger.dart';
import 'backup_service.dart';

part 'notification_medication_part.dart';
part 'notification_appointments_part.dart';
part 'notification_checkins_part.dart';
part 'notification_base_part.dart';

class NotificationHelper extends _NotificationBase
    with
        _NotificationMedicationMixin,
        _NotificationAppointmentsMixin,
        _NotificationCheckinsMixin {
  static final NotificationHelper instance = NotificationHelper._();

  /// Route die geopend moet worden nadat de gebruiker op een check-in
  /// notificatie heeft getikt. De navigator leest dit uit zodra de app weer
  /// vooraan staat; daarna wordt het gewist.
  String? _pendingCheckinRoute;

  /// Hetzelfde voor het weekoverzicht: de zondagavond-melding opent het rapport.
  bool _pendingWeekDigest = false;

  /// Hetzelfde voor de backup-herinnering: de melding opent de instellingen.
  bool _pendingBackupReminder = false;

  /// Al aangevinkt: een backup-herinnering werd getikt.
  bool consumePendingBackupReminder() {
    final v = _pendingBackupReminder;
    _pendingBackupReminder = false;
    return v;
  }

  /// Al aangevinkt: een weekoverzicht-melding werd getikt.
  bool consumePendingWeekDigest() {
    final v = _pendingWeekDigest;
    _pendingWeekDigest = false;
    return v;
  }

  /// Is [initialize] al gedraaid in deze isolate?
  ///
  /// WAAROM DIT NODIG IS
  /// `initialize()` wordt twee keer aangeroepen: eenmaal in `main.dart` bij
  /// het opstarten en eenmaal vanuit het dashboard (`_setupNotifications`).
  /// De tweede aanroep las de launch-details van de plugin opnieuw.
  /// `getNotificationAppLaunchDetails()` bepaalt "is de app vanuit een
  /// notificatie gestart" uit `mainActivity.getIntent()`, en die intent blijft
  /// de notificatie-intent zolang er geen nieuwe intent komt (de plugin zet
  /// hem alleen in `onNewIntent`). De payload werd daardoor een tweede keer
  /// verwerkt, zette `_pendingCheckinRoute` nóg eens klaar, en de volgende
  /// resume pushte het check-in scherm opnieuw — een leeg scherm met
  /// terug-pijl, precies waar de gebruiker net "Opslaan & sluiten" had gedrukt.
  bool _initialized = false;

  /// Pakt (en wist) de wachtende check-in route, of null als er niets wacht.
  String? consumePendingCheckinRoute() {
    final route = _pendingCheckinRoute;
    _pendingCheckinRoute = null;
    return route;
  }
  /// Is de tijdzone in DEZE isolate al gezet?
  ///
  /// Bewust per isolate: de WorkManager-taak draait in een eigen isolate met
  /// eigen globals. Statisch overerving helpt daar niet.
  static bool _tzReady = false;

  /// Zet de lokale tijdzone, precies één keer per isolate.
  ///
  /// WAAROM DIT EEN EIGEN METHODE IS
  /// [tz.initializeTimeZones] zet de lokale zone op **UTC** (zie
  /// timezone/lib/src/env.dart: `_local = _UTC`). Zonder een volgende
  /// [tz.setLocalLocation] rekent alles in UTC — in Nederland scheelt dat in de
  /// zomer 2 uur, dus een melding van 19:30 komt dan om 21:30.
  ///
  /// Dat gebeurde op twee plekken:
  ///  1. de fallback in de catch deed alleen een debugPrint en zette dus niets;
  ///  2. de WorkManager-taak riep initialize() nooit aan, waardoor `tz.local`
  ///     in die isolate zelfs een LateInitializationError gooide en de hele
  ///     herplanning stil mislukte.
  ///
  /// Vandaar: idempotent, en aangeroepen op ELK pad dat plant.
  Future<void> _ensureTimeZoneInitialized() async {
    if (_tzReady) return;

    // initializeTimeZones() reset de lokale zone naar UTC, dus mag maar één
    // keer per isolate gebeuren. De _tzReady-guard hierboven regelt dat.
    tz.initializeTimeZones();

    try {
      final timezoneInfo = await FlutterTimezone.getLocalTimezone();
      // flutter_timezone 5.0.x geeft een object wiens identifier de IANA-naam is.
      final String timeZoneName = timezoneInfo.identifier.isNotEmpty
          ? timezoneInfo.identifier
          : timezoneInfo.toString();
      tz.setLocalLocation(tz.getLocation(timeZoneName));
      _tzReady = true;
      debugPrint('Timezone set to: $timeZoneName');
      return;
    } catch (e) {
      debugPrint('Kon tijdzone niet via de plugin bepalen: $e');
    }

    // Fallback: bouw een vaste zone op basis van de UTC-offset van het toestel.
    // Nodig omdat tz zonder setLocalLocation op UTC blijft en alle meldingen
    // dan uren verschoven worden.
    try {
      final offset = DateTime.now().timeZoneOffset;
      final uren = offset.inHours;
      if (offset.inMinutes % 60 != 0) {
        // Halve/hele-kwartierzones (bijv. India) zijn niet als Etc/GMT-zone
        // uit te drukken. Dan blijft het bij UTC + een duidelijke waarschuwing.
        AppLogger.warning(
            'Tijdzone heeft een niet-heel-uur offset ($offset); valt terug op UTC');
        _tzReady = true;
        return;
      }
      // Let op het teken: in de tz-database betekent Etc/GMT+2 juist UTC-2.
      final naam = 'Etc/GMT${uren >= 0 ? '-' : '+'}${uren.abs()}';
      tz.setLocalLocation(tz.getLocation(naam));
      _tzReady = true;
      debugPrint('Fallback tijdzone gezet op $naam (offset=$offset)');
    } catch (e) {
      AppLogger.warning('Kon ook geen fallback-tijdzone zetten: $e');
      _tzReady = true; // niet blijven proberen; UTC is dan het beste wat we hebben
    }
  }


  NotificationHelper._();

  Future<void> initialize() async {
    if (kIsWeb) return;
    // Idempotent: main.dart én het dashboard roepen dit aan. Zonder deze guard
    // leest de tweede aanroep de launch-details opnieuw en zet de check-in
    // route nog eens klaar — zie de uitleg bij _initialized.
    if (_initialized) return;
    _initialized = true;

    try {
      await _ensureTimeZoneInitialized();

      const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      final initialized = await _notifications.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: _onNotificationResponse,
        onDidReceiveBackgroundNotificationResponse: notificationBackgroundHandler,
      );
      if (initialized == null || !initialized) {
        AppLogger.warning('Notificatie initialisatie mislukt of geweigerd');
        return;
      }

      // Koude start vanuit een notificatie: als de app niet liep toen de
      // gebruiker tikte, komt de payload NIET via de callback hierboven maar
      // via de launch-details van de plugin. Zonder deze regel zou tikken op
      // een melding bij een afgesloten app de app wel openen, maar niet
      // doornavigeren naar de check-in.
      final launchDetails = await _notifications.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp ?? false) {
        final payload = launchDetails?.notificationResponse?.payload;
        if (payload != null) {
          // Check-in-payloads bij een koude start negeren. Android hergebruikt
          // de launch-intent wanneer de taak (bijv. vanuit Recents) opnieuw
          // wordt gestart; de plugin blijft dan `didNotificationLaunchApp`
          // melden. Het gevolg was dat de app bij elke start opnieuw naar het
          // ochtend-/avondcheck-in scherm sprong. Een echte tik op de melding
          // loopt via onDidReceiveNotificationResponse en navigeert wél.
          // Medicatie-acties (bijv. "Ingenomen") blijven hier wel verwerkt.
          if (payload.startsWith('checkin:')) {
            AppLogger.debug(
                'Check-in launch-payload genegeerd bij koude start: $payload');
          } else {
            _onNotificationResponse(launchDetails!.notificationResponse!);
          }
        }
      }

      // Request runtime permissions (notification + exact alarm).
      // This is required on Android 12+ for medication reminders to fire on time.
      await requestNotificationPermissions();
    } catch (e) {
      AppLogger.error('Notificatie initialisatie error', error: e);
    }
  }

  /// Check and request all required permissions at runtime.
  /// Shows system settings when needed and returns true if all critical
  /// permissions are granted.
  Future<bool> requestNotificationPermissions() async {
    if (kIsWeb) return true;

    try {
      // POST_NOTIFICATIONS (Android 13+)
      final notifStatus = await Permission.notification.request();
      if (!notifStatus.isGranted) {
        AppLogger.warning('Notification permission denied');
        return false;
      }

      // Exact alarm (Android 12+). SCHEDULE_EXACT_ALARM is a special permission:
      // it can only be granted by the user through the system settings.
      final androidImpl = _notifications.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidImpl != null) {
        final canScheduleExact = await androidImpl.canScheduleExactNotifications() ?? false;
        if (!canScheduleExact) {
          AppLogger.warning('Exact alarm permission not granted; opening system settings');
          await androidImpl.requestExactAlarmsPermission();
        }
      }

      return true;
    } catch (e) {
      AppLogger.error('Permission request error', error: e);
      return false;
    }
  }

  /// Open the system battery optimization settings so the user can disable
  /// battery optimization for this app. Without this, scheduled alarms may not
  /// fire reliably in the background.
  Future<bool> openBatteryOptimizationSettings() async {
    if (kIsWeb) return true;
    try {
      final status = await Permission.ignoreBatteryOptimizations.status;
      if (!status.isGranted) {
        final result = await Permission.ignoreBatteryOptimizations.request();
        return result.isGranted;
      }
      return true;
    } catch (e) {
      AppLogger.error('Battery optimization request error', error: e);
      return false;
    }
  }

  /// Controleer of alle benodigde notificatiepermissies zijn gegeven.
  /// Opent de systeeminstellingen als SCHEDULE_EXACT_ALARM ontbreekt.
  /// Geeft true terug als het veilig is om exacte alarmen in te plannen.
  Future<bool> ensurePermissions() async {
    if (kIsWeb) return true;
    try {
      final notifStatus = await Permission.notification.request();
      if (!notifStatus.isGranted) {
        AppLogger.warning('Notification permission denied');
        return false;
      }

      final androidImpl = _notifications.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidImpl == null) return true;

      final canScheduleExact = await androidImpl.canScheduleExactNotifications() ?? false;
      if (!canScheduleExact) {
        AppLogger.warning('Exact alarm permission denied; opening settings');
        await androidImpl.requestExactAlarmsPermission();
        // Return false; app will reschedule on next startup or user can manually retry.
        return false;
      }
      return true;
    } catch (e) {
      AppLogger.error('ensurePermissions error', error: e);
      return false;
    }
  }

  /// Reschedule all medication reminders from the database. Useful after
  /// reboot or app restart. **Important:** Cancels ALL existing medication
  /// Alleen schema's van ACTIEVE medicijnen verdienen een herinnering.
  /// Gestopte middelen (config met deleted-vlag) houden hun schema-rij
  /// zodat heractiveren weer werkt; zij mogen hier niet langskomen.
  static List<Map<String, dynamic>> remindableSchedules(
    List<Map<String, dynamic>> configs,
    List<Map<String, dynamic>> schedules,
  ) {
    final actieveIds = <int>{};
    for (final c in configs) {
      final id = c['id'];
      final v = id is int ? id : int.tryParse(id?.toString() ?? '');
      if (v != null) actieveIds.add(v);
    }
    return schedules.where((s) {
      final enabledStr = s['enabled']?.toString() ?? '0';
      final enabled = enabledStr == '1' || enabledStr.toLowerCase() == 'true';
      if (!enabled) return false;
      final midRaw = s['medication_id'];
      final mid = midRaw is int ? midRaw : int.tryParse(midRaw?.toString() ?? '');
      return mid != null && actieveIds.contains(mid);
    }).toList();
  }

  Future<void> scheduleDailyNotification({
    required int hour,
    required int minute,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (kIsWeb) return;

    try {
      final now = tz.TZDateTime.now(tz.local);
      var scheduledDate = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day,
        hour,
        minute,
      );

      if (scheduledDate.isBefore(now)) {
        scheduledDate = scheduledDate.add(const Duration(days: 1));
      }

      final androidDetails = AndroidNotificationDetails(
        'daily_reminders',
        NotifStrings.dailyReminders,
        channelDescription: NotifStrings.dailyRemindersDesc,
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

      final details = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      await _notifications.zonedSchedule(
        id: 0,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: payload,
        matchDateTimeComponents: DateTimeComponents.time,
      );

      debugPrint('Daily notification scheduled for $hour:${minute.toString().padLeft(2, '0')}');
    } catch (e) {
      AppLogger.error('Daily notification scheduling error', error: e);
    }
  }

  Future<void> showImmediateNotification({
    required String title,
    required String body,
    String? payload,
  }) async {
    if (kIsWeb) return;

    try {
      final androidDetails = AndroidNotificationDetails(
        'immediate_notifications',
        NotifStrings.immediateNotifications,
        channelDescription: NotifStrings.immediateNotificationsDesc,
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

      final details = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      await _notifications.show(
        id: DateTime.now().millisecondsSinceEpoch % 100000,
        title: title,
        body: body,
        notificationDetails: details,
        payload: payload,
      );

      // Controleer of het icoon er echt is. R8/shrinkResources kan het
      // notificatie-icoon uit de bundle gooien (het wordt alleen via een
      // string aangeduid, niet vanuit XML), en dan mislukt een notificatie
      // ZONDER foutmelding: de aanroep hierboven slaagt gewoon. Zonder deze
      // controle meldt de app "verstuurd" terwijl er niets verschijnt.
      final androidImpl = _notifications.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final enabled = await androidImpl?.areNotificationsEnabled();
      if (enabled == false) {
        AppLogger.warning(
            'Notificatie verstuurd, maar meldingen staan UIT voor deze app '
            '(systeeminstelling). De gebruiker ziet nu niets.');
      }
    } catch (e, stackTrace) {
      // Niet stil inslikken: de aanroeper moet kunnen tonen dat het mislukte.
      // Eerder stond hier alleen een debugPrint, waardoor een echte fout
      // onzichtbaar bleef en de UI 'verstuurd' meldde.
      AppLogger.error('Immediate notification error', error: e, stackTrace: stackTrace);
      rethrow;
    }
  }

  Future<void> showTestNotification() async {
    await showImmediateNotification(
      title: NotifStrings.testNotification,
      body: NotifStrings.testNotificationBody,
    );
  }

  Future<void> showTestNotificationAt({required int hour, required int minute}) async {
    if (kIsWeb) return;
    try {
      final now = tz.TZDateTime.now(tz.local);
      var scheduledTime = tz.TZDateTime(
        tz.local, now.year, now.month, now.day, hour, minute,
      );
      if (scheduledTime.isBefore(now)) {
        scheduledTime = scheduledTime.add(const Duration(days: 1));
      }

      final androidDetails = AndroidNotificationDetails(
        'test_notifications', NotifStrings.testNotifications,
        channelDescription: NotifStrings.testNotificationsDesc,
        importance: Importance.high, priority: Priority.high,
        showWhen: true, enableVibration: true, playSound: true,
      );
      const iosDetails = DarwinNotificationDetails(
        presentAlert: true, presentBadge: true, presentSound: true,
      );
      final details = NotificationDetails(android: androidDetails, iOS: iosDetails);

      final formattedTime =
          '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
      await _notifications.zonedSchedule(
        id: 99999,
        title: NotifStrings.testNotification,
        body: NotifStrings.testNotificationScheduledBody(formattedTime),
        scheduledDate: scheduledTime,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
      debugPrint('Test notification scheduled for $scheduledTime');
    } catch (e) {
      debugPrint('Test notification scheduling error: $e');
      rethrow;
    }
  }

  Future<void> cancelAllReminders() async {
    if (kIsWeb) return;
    try {
      await _notifications.cancelAll();
      debugPrint('All reminders cancelled');
    } catch (e) {
      debugPrint('Cancel all error: $e');
    }
  }

  Future<int> getPendingNotificationCount() async {
    try {
      final pending = await _notifications.pendingNotificationRequests();
      return pending.length;
    } catch (e) {
      debugPrint('Error getting pending: $e');
      return 0;
    }
  }

  // ---------------------------------------------------------------------------
  // Check-in herinneringen (ochtend + avond)
  // ---------------------------------------------------------------------------

  /// Vaste ID's buiten het bereik dat medicatie (<10000 + id) en afspraken
  /// (id*100 % 100000, dus <100000) gebruiken, zodat er geen collisie is.
  static const int _ochtendNotifId = 900001;
  static const int _avondNotifId = 900002;
  static const int _bedtijdNotifId = 900003;
  static const int _weekDigestNotifId = 900300;
  static const int _backupReminderNotifId = 900400;
  static const String backupReminderAanKey = 'backup_herinnering_aan';
  static const String weekDigestAanKey = 'notif_weekdigest_aan';
  static const String weekDigestTijdKey = 'notif_weekdigest_tijd';
  static const String defaultWeekDigestTijd = '20:00';

  static const String _ochtendKey = 'notif_ochtend_tijd';
  static const String _avondKey = 'notif_avond_tijd';
  static const String _bedtijdKey = 'notif_bedtijd_tijd';
  static const String _ochtendAanKey = 'notif_ochtend_aan';
  static const String _avondAanKey = 'notif_avond_aan';
  static const String _bedtijdAanKey = 'notif_bedtijd_aan';

  /// Standaardtijden wanneer de gebruiker niets heeft ingesteld.
  static const String defaultOchtendTijd = '08:00';
  static const String defaultAvondTijd = '21:00';
  static const String defaultBedtijdTijd = '18:30';

  /// Naam van de resolved tijdzone (bv. Europe/Amsterdam), zichtbaar in
  /// Instellingen. Valt de init terug op UTC, dan valt dat hier direct op:
  /// meldingen komen dan uren verschoven (UTC kan "nooit" niet verklaren,
  /// hooguit te laat).
  static String get tijdzoneNaam {
    try {
      return tz.TZDateTime.now(tz.local).location.name;
    } catch (_) {
      return '?';
    }
  }

  /// Wanneer gaat deze herinnering daadwerkelijk af?
  ///
  /// Nodig omdat het instellen van een tijd die vandaag al voorbij is niet
  /// "niets doet": de melding gaat dan naar morgen. Zonder deze terugkoppeling
  /// lijkt dat op een storing — de gebruiker kiest 19:30 om 19:34 en er
  /// gebeurt niets.
  ///
  /// Geeft (moment, isMorgen) terug.
  static ({DateTime moment, bool morgen}) volgendeMoment(String tijd) {
    final parts = tijd.split(':');
    final hour = int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 8;
    final minute = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0;

    final now = DateTime.now();
    var moment = DateTime(now.year, now.month, now.day, hour, minute);
    var morgen = false;
    if (!moment.isAfter(now)) {
      moment = moment.add(const Duration(days: 1));
      morgen = true;
    }
    return (moment: moment, morgen: morgen);
  }

  static bool _asBool(dynamic v, bool fallback) {
    if (v == null) return fallback;
    final s = v.toString().toLowerCase();
    if (s == '1' || s == 'true') return true;
    if (s == '0' || s == 'false') return false;
    return fallback;
  }

  /// Volgende moment waarop de backup-herinnering mag komen: 14 dagen na de
  /// laatste backup, om 10:00. Staat de laatste backup al langer dan 14 dagen
  /// geleden, dan schuift de datum telkens 14 dagen op tot hij in de toekomst
  /// ligt. Zonder eerdere backup: 14 dagen vanaf nu.
  static DateTime volgendeBackupHerinnering(DateTime nu, DateTime? laatsteBackup) {
    final basis = laatsteBackup ?? nu;
    var next = DateTime(basis.year, basis.month, basis.day + 14, 10);
    while (!next.isAfter(nu)) {
      next = DateTime(next.year, next.month, next.day + 14, 10);
    }
    return next;
  }

  Future<void> _onNotificationResponse(NotificationResponse response) async {
    final payload = response.payload;
    final actionId = response.actionId;

    // Bedtijdvraag: open het korte invulscherm voor vanavond.
    if (payload == 'bedtijd:avond') {
      _pendingCheckinRoute = '/bedtime';
      AppLogger.debug('Bedtijdvraag-notificatie geopend');
      return;
    }

    // Check-in herinnering: stuur de app naar het juiste scherm. De payload
    // wordt door de navigator opgepikt zodra de app weer vooraan staat.
    if (payload == 'digest:week') {
      _pendingWeekDigest = true;
      AppLogger.debug('Weekoverzicht-notificatie geopend');
      return;
    }

    if (payload == 'backup:herinnering') {
      _pendingBackupReminder = true;
      AppLogger.debug('Backup-herinnering geopend');
      return;
    }

    if (payload != null && payload.startsWith('checkin:')) {
      // Expliciete mapping in plaats van de routenaam uit de payload bouwen:
      // de payload zegt 'ochtend'/'avond' (NL, want dat is de stabiele
      // interne naam) maar de routes heten /morning-checkin en
      // /evening-checkin. Stringconcatenatie leverde hier een niet-bestaande
      // route op, waardoor tikken op de melding niets deed.
      final soort = payload.split(':').length > 1 ? payload.split(':')[1] : '';
      _pendingCheckinRoute = const {
        'ochtend': '/morning-checkin',
        'avond': '/evening-checkin',
      }[soort];
      AppLogger.debug('Check-in notificatie geopend: $_pendingCheckinRoute');
      return;
    }

    if (payload != null && payload.startsWith('medication:')) {
      final medicationId = int.tryParse(payload.split(':')[1]);
      if (medicationId != null) {
        final today = DateFormat('yyyy-MM-dd').format(DateTime.now());

        await ensureInitialized();

        if (actionId == 'taken') {
          await db.insertMedicationIntakeMap({
            'medication_id': medicationId,
            'date': today,
            'aantal_ingenomen': 1,
          });
          AppLogger.debug('Medication $medicationId marked as taken');
        } else if (actionId == 'skip') {
          await db.insertMedicationIntakeMap({
            'medication_id': medicationId,
            'date': today,
            'aantal_ingenomen': 0,
          });
          AppLogger.debug('Medication $medicationId marked as skipped');
        } else if (actionId == 'snooze') {
          // De notificatie wordt hieronder direct 15 minuten later gepland.
          debugPrint('Snoozing medication $medicationId for 15 minutes...');
          
          // Reschedule a one-time notification for 15 mins from now
          // Snooze krijgt een EIGEN id — met het vaste medicatie-id zou de
          // dagelijkse herhalende herinnering definitief vervangen worden
          // door deze eenmalige snooze.
          await _notifications.zonedSchedule(
            id: 5000000 + (medicationId % 400000),
            title: NotifStrings.medicationReminderShort,
            body: NotifStrings.timeToTakeMedicationSnoozed(),
            scheduledDate: tz.TZDateTime.now(tz.local).add(const Duration(minutes: 15)),
            notificationDetails: NotificationDetails(
              android: AndroidNotificationDetails(
                'medication_reminders',
                NotifStrings.medicationReminders,
                importance: Importance.max,
                priority: Priority.max,
              ),
            ),
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            payload: 'medication:$medicationId',
          );
        }
        // Wie zijn medicijn al heeft afgevinkt (of bewust heeft overgeslagen)
        // hoeft vandaag geen herinnering meer. Eerst de bestaande melding
        // direct annuleren en daarna alles herplannen, zodat de rest van
        // vandaag niet meer afgaat — ook als het herplannen zelf mislukt.
        if (actionId == 'taken' || actionId == 'skip') {
          try {
            await cancelMedicationReminder(medicationId);
          } catch (e) {
            AppLogger.error('Medicatie-herinnering annuleren mislukt', error: e);
          }
          try {
            await rescheduleAllMedicationReminders();
          } catch (e) {
            AppLogger.error('Reschedule na medicatie-actie mislukt', error: e);
          }
        }
      }
    }
  }
}

/// Wordt in een aparte achtergrond-isolate aangeroepen wanneer de gebruiker
/// een notificatie-actie kiest terwijl de app niet actief is (bijv. "Genomen"
/// of "Overslaan"). Zonder deze handler deed de actie niets: de inname werd
/// niet vastgelegd en de herinnering bleef daardoor terugkomen.
@pragma('vm:entry-point')
void notificationBackgroundHandler(NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await initDatabase();
    await NotificationHelper.instance.initialize();
    await NotificationHelper.instance._onNotificationResponse(response);
  } catch (e, stackTrace) {
    AppLogger.error(
      'Achtergrond-notificatieactie mislukt',
      error: e,
      stackTrace: stackTrace,
    );
  }
}
