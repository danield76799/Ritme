import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'generated/l10n/app_localizations.dart';

// Services
import 'services/backup_service.dart';
import 'services/boot_service.dart';
import 'services/notification_helper.dart';
import 'services/widget_service.dart';
import 'services/work_manager_service.dart';

// Screens
import 'screens/activities_detail_screen.dart';
import 'screens/activity_screen.dart';
import 'screens/appointments_screen.dart';
import 'screens/crisisplan_screen.dart';
import 'screens/help_screen.dart';
import 'screens/login_screen.dart';
import 'screens/medication_schedule_screen.dart';
import 'screens/medication_screen.dart';
import 'screens/dagboek_screen.dart';
import 'screens/mood_assessment_screen.dart';
import 'screens/morning_checkin_screen.dart';
import 'screens/evening_checkin_screen.dart';
import 'screens/bedtime_question_screen.dart';
import 'screens/rapport_screen.dart';
import 'screens/rhythm_detail_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/sleep_detail_screen.dart';
import 'screens/statistics_screen.dart' show StatistiekenScherm;
import 'screens/voortekenen_screen.dart';
import 'screens/weight_screen.dart';
import 'screens/maandkalender_screen.dart';
import 'services/theme_service.dart';

// Pages & Utils
import 'pages/splash_screen.dart' show SplashScreenWrapper;
import 'service_locator.dart';
import 'theme/app_theme.dart';
import 'utils/logger.dart';
import 'utils/pin_lockout.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppLogger.init();

  // Async fouten buiten de Flutter-error-zone ook in het logboek.
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLogger.error('Uncaught async error', error: error, stackTrace: stack);
    return true;
  };

  FlutterError.onError = (FlutterErrorDetails details) {
    AppLogger.error(
      'Flutter error',
      error: details.exception,
      stackTrace: details.stack,
    );
    FlutterError.presentError(details);
  };

  try {
    // Alle locales laden (de app volgt de systeemtaal) en Intl dezelfde
    // taal laten gebruiken, anders tonen DateFormat-aanroepen zonder
    // expliciete locale Engelse maandnamen in een Nederlandse app.
    await initializeDateFormatting();
    final systeemLocale = WidgetsBinding.instance.platformDispatcher.locale;
    Intl.defaultLocale = systeemLocale.toLanguageTag();
    await initDatabase();

    if (kReleaseMode) {
      // Vriendelijke fallback bij een onverwachte widget-bouwfout in release,
      // zonder afhankelijkheid van AppLocalizations (die hier ontbreekt).
      ErrorWidget.builder = (FlutterErrorDetails details) => const Material(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.error_outline, color: Colors.red, size: 48),
                    SizedBox(height: 12),
                    Text(
                      'Er is iets misgegaan / Something went wrong.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
          );
    }

    runApp(const RitmeApp());

    if (!kIsWeb) {
      // Start meldingen, auto-backup, widget en WorkManager asynchroon ná
      // runApp zodat de app direct opent zonder te wachten op alarmplanning.
      unawaited(_initBackgroundServices());
    }
  } catch (e, stack) {
    AppLogger.error('Fatal startup error', error: e, stackTrace: stack);
    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              // Deze tekst staat BUITEN de RitmeApp, dus er is geen
              // AppLocalizations beschikbaar. Daarom bewust tweetalig: de
              // gebruiker ziet in elk geval zijn eigen taal erbij.
              child: Text(
                'Ritme kon niet starten / could not start.\n\n'
                'Fout / error: $e\n\n'
                'Herinstalleer of reboot de app / reinstall or reboot.',
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Initialiseert achtergrond- en platformservices ná [runApp], zodat een koude
/// start direct het eerste scherm tekent in plaats van te wachten op
/// alarmplanning en achtergrondtaken.
Future<void> _initBackgroundServices() async {
  try {
    await NotificationHelper.instance.initialize();
    await BootService.initialize();
    final permissionsOk = await NotificationHelper.instance.ensurePermissions();
    await NotificationHelper.instance.openBatteryOptimizationSettings();
    final rescheduled =
        await NotificationHelper.instance.rescheduleAllMedicationReminders();
    AppLogger.info(
      'Startup reschedule completed: $rescheduled medication reminders scheduled (exactAlarm=$permissionsOk)',
    );
    final recovered = await BootService.rescheduleIfEmpty();
    if (recovered > 0) {
      AppLogger.info(
        'Recovered $recovered reminders after empty pending queue',
      );
    }
  } catch (e, stackTrace) {
    AppLogger.error(
      'Notificatie-initialisatie bij opstart mislukt (niet-fataal)',
      error: e,
      stackTrace: stackTrace,
    );
  }

  // Automatische backup als het gekozen interval verstreken is.
  try {
    final gemaakt = await BackupService.maybeAutoBackup();
    if (gemaakt) {
      AppLogger.info('Startup: automatische backup gemaakt');
      await NotificationHelper.instance.rescheduleBackupReminder();
    }
  } catch (e, stackTrace) {
    AppLogger.error(
      'Automatische backup bij opstart mislukt (niet-fataal)',
      error: e,
      stackTrace: stackTrace,
    );
  }

  try {
    await WidgetService.initialize();
  } catch (e, stackTrace) {
    AppLogger.error(
      'Widget-initialisatie mislukt (niet-fataal)',
      error: e,
      stackTrace: stackTrace,
    );
  }

  try {
    await WorkManagerService.initialize();
  } catch (e, stackTrace) {
    AppLogger.error(
      'WorkManager initialization failed (non-fatal)',
      error: e,
      stackTrace: stackTrace,
    );
  }
}

class RitmeApp extends StatefulWidget {
  const RitmeApp({super.key});

  /// Globale toegang tot de actieve app-state zodat schermen de thema-modus
  /// kunnen wijzigen (bijv. vanuit Instellingen).
  static RitmeAppState? of(BuildContext context) =>
      context.findAncestorStateOfType<RitmeAppState>();

  @override
  RitmeAppState createState() => RitmeAppState();
}

class RitmeAppState extends State<RitmeApp> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  ThemeMode themeMode = ThemeMode.system;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadThemeMode();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _pausedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final pausedAt = _pausedAt;
      _pausedAt = null;
      if (AppLockGuard.shouldLockOnResume(
        pausedAt: pausedAt,
        now: DateTime.now(),
        unlocked: AppLockGuard.isUnlocked,
        lockScreenVisible: AppLockGuard.isLockScreenVisible,
      )) {
        _lockApp();
      }
    }
  }

  Future<void> _lockApp() async {
    try {
      final hasPin = await db.hasPinSet();
      if (!hasPin || !mounted || AppLockGuard.isLockScreenVisible) return;
      final nav = _navigatorKey.currentState;
      if (nav == null) return;
      AppLockGuard.isUnlocked = false;
      AppLockGuard.isLockScreenVisible = true;
      await nav.push(
        MaterialPageRoute(
          builder: (_) => const LoginScreen(unlockOnly: true),
        ),
      );
    } catch (e, stack) {
      AppLogger.error('Inactiviteitsvergrendeling mislukt', error: e, stackTrace: stack);
    }
  }

  Future<void> _loadThemeMode() async {
    final mode = await ThemeService.instance.getThemeMode();
    if (mounted) setState(() => themeMode = mode);
  }

  void setThemeMode(ThemeMode mode) {
    setState(() => themeMode = mode);
    ThemeService.instance.setThemeMode(mode);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Ritme - SRT Tracker',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const SplashScreenWrapper(),
      routes: {
        '/mood': (context) => const MoodAssessmentScreen(),
        '/dagboek': (context) => DagboekScreen(
          initialDate: ModalRoute.of(context)?.settings.arguments as String?,
        ),
        '/morning-checkin': (context) => MorningCheckInScreen(
          initialDate: ModalRoute.of(context)!.settings.arguments as String?,
        ),
        '/evening-checkin': (context) => EveningCheckInScreen(
          initialDate: ModalRoute.of(context)!.settings.arguments as String?,
        ),
        '/bedtime': (context) => const BedtimeQuestionScreen(),
        '/activity': (context) => const ActivityScreen(),
        '/medication': (context) => const MedicationScreen(),
        '/settings': (context) => const SettingsScreen(),
        '/medication-schedule': (context) => const MedicationScheduleScreen(),
        '/weight': (context) => const WeightScreen(),
        '/appointments': (context) => const AppointmentsScreen(),
        '/statistics': (context) => const StatistiekenScherm(),
        '/sleep-detail': (context) => const SleepDetailScreen(),
        '/rhythm-detail': (context) => const RhythmDetailScreen(),
        '/activities-detail': (context) => const ActivitiesDetailScreen(),
        '/help': (context) => const HelpScreen(),
        '/voortekenen': (context) => const VoortekenenScreen(),
        '/crisisplan': (context) => const CrisisPlanScreen(),
        '/maandkalender': (context) => const MaandkalenderScreen(),
        '/rapport': (context) => const RapportScreen(),
      },
    );
  }
}
