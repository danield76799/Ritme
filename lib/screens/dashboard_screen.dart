import 'package:flutter/material.dart';
import 'package:animations/animations.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import '../theme/app_theme.dart';
import '../widgets/sparkline.dart';
import '../services/rapport_strings.dart';
import '../widgets/vandaag_strip.dart';
import '../service_locator.dart';
import '../services/notification_helper.dart';
import '../services/bipolar_alert_service.dart';
import '../utils/datum_sleutel.dart';
import '../utils/logger.dart';
import '../utils/pin_lockout.dart';
import '../widgets/weekly_mood_chart.dart';
import '../widgets/weekly_sleep_chart.dart';
import '../widgets/metric_card_shell.dart';
import '../widgets/tile_accent.dart';
import '../widgets/week_strip.dart';
import 'login_screen.dart';
import 'mood_assessment_screen.dart';
import 'morning_checkin_screen.dart';
import 'evening_checkin_screen.dart';
import 'dagboek_screen.dart';
import 'activity_screen.dart';
import 'medication_screen.dart';
import 'weight_screen.dart';
import 'appointments_screen.dart';
import 'voortekenen_screen.dart';
import 'crisisplan_screen.dart';
import 'rapport_screen.dart';
import 'sleep_detail_screen.dart';
import 'rhythm_detail_screen.dart';
import 'statistics_screen.dart' show StatistiekenScherm;
import '../generated/l10n/app_localizations.dart';
import '../utils/stemming_waarden.dart';

part 'dashboard_cards_part.dart';
part 'dashboard_widgets_part.dart';

enum AlertSeverity { high, medium }

const _lucideIcons = <String, IconData>{
  'heartPulse': Icons.monitor_heart,
  'settings': Icons.settings,
  'moreVertical': Icons.more_vert,
  'barChart': Icons.bar_chart,
  'scale': Icons.scale,
  'calendarDays': Icons.calendar_month,
  'alertTriangle': Icons.warning_amber,
  'fileText': Icons.description,
  'helpCircle': Icons.help_outline,
  'logOut': Icons.logout,
  'sun': Icons.wb_sunny,
  'moonStar': Icons.nightlight_round,
  'pill': Icons.medication,
  'bookOpen': Icons.menu_book,
  'bedDouble': Icons.bed,
  'activity': Icons.directions_run,
  'smile': Icons.mood_rounded,
};

IconData lucideIcon(String name) => _lucideIcons[name] ?? Icons.help_outline;

const avondSrmTypes = {'Avondeten', 'Naar bed'};

bool ochtendGedaan(Map<String, dynamic> log) {
  final s = log['uren_slaap'];
  final sNum = s is num ? s.toDouble() : double.tryParse(s?.toString() ?? '');
  final a = log['awake_minutes'];
  final aNum = a is num ? a.toInt() : int.tryParse(a?.toString() ?? '') ?? 0;
  final q = log['q4_slaapbehoefte'];
  return (sNum != null && sNum > 0) || aNum > 0 || q != null;
}

bool avondGedaan(Iterable<Map<String, dynamic>> activiteiten, String datum) {
  return activiteiten.any((a) {
    if (a['date']?.toString() != datum) return false;
    if (!avondSrmTypes.contains(a['activity_type']?.toString() ?? '')) {
      return false;
    }
    return (a['actual_time']?.toString() ?? '').isNotEmpty;
  });
}

String _datumStr(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

List<String> weekVenster(DateTime datum) {
  final end = DateTime(datum.year, datum.month, datum.day);
  final start = end.subtract(const Duration(days: 6));
  return [_datumStr(start), _datumStr(end)];
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  Map<String, dynamic>? _settings;
  bool _isLoading = true;
  double _sleepQuality = 0.0;
  double _rhythmStability = 0.0;
  DateTime? _lastUpdated;
  List<Map<String, dynamic>> _weeklyLogs = [];
  List<Map<String, dynamic>> _dailyLogs = [];

  // Kerncijfers van vandaag voor de Vandaag-strook.
  double? _moodVandaag;
  double? _moodDelta;
  double? _slaapVandaag;
  double? _slaapDelta;
  int _medTaken = 0;
  int _medExpected = 0;
  Set<String> _checkinTypes = {};
  List<Map<String, dynamic>> _srmActivitiesList = [];
  List<Alert> _alerts = [];
  DateTime _selectedDate = DateTime.now();
  _SleepPeriod _sleepPeriod = _SleepPeriod.fourteenDays;
  Map<String, double> _sleepPerDay = const {};
  int _dagStreak = 0;

  late AnimationController _staggerController;
  late List<Animation<double>> _cardAnimations;
  late Animation<double> _greetingAnimation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initAnimations();
    _loadData();
    _setupNotifications();
    _openPendingCheckin();
  }

  void _initAnimations() {
    _staggerController = AnimationController(
      duration: const Duration(milliseconds: 900),
      vsync: this,
    );
    _greetingAnimation = CurvedAnimation(
      parent: _staggerController,
      curve: const Interval(0.0, 0.4, curve: Curves.easeOutCubic),
    );
    _cardAnimations = List.generate(12, (index) {
      final start = 0.2 + (index * 0.06).clamp(0.0, 0.5);
      final end = (start + 0.35).clamp(0.0, 1.0);
      return CurvedAnimation(
        parent: _staggerController,
        curve: Interval(start, end, curve: Curves.easeOutCubic),
      );
    });
    _staggerController.forward();
  }

  @override
  void dispose() {
    _staggerController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadData();
      _openPendingCheckin();
    }
  }

  void _openPendingCheckin() {
    if (NotificationHelper.instance.consumePendingWeekDigest() && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pushNamed(context, '/rapport');
      });
      return;
    }
    if (NotificationHelper.instance.consumePendingBackupReminder() && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pushNamed(context, '/settings');
      });
      return;
    }
    final route = NotificationHelper.instance.consumePendingCheckinRoute();
    if (route == null || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.pushNamed(context, route).then((_) {
        if (mounted) _loadData();
      });
    });
  }

  Future<void> _loadData() async {
    try {
      final now = DateTime.now();
      final twoWeeksAgo = now.subtract(const Duration(days: 14));
      final startDateStr =
          '${twoWeeksAgo.year}-${twoWeeksAgo.month.toString().padLeft(2, '0')}-${twoWeeksAgo.day.toString().padLeft(2, '0')}';
      final endDateStr =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      final results = await Future.wait([
        db.getSettings(),
        db.getDailyLogsRange(startDateStr, endDateStr),
        db.getSrmActivitiesRange(startDateStr, endDateStr),
        db.getMedicationConfigs(),
        db.getMedicationSchedules(),
        db.getMedicationIntakeRange(startDateStr, endDateStr),
        db.getDagboek(endDateStr).catchError((Object e, StackTrace stack) {
          AppLogger.warning(
            'Dagboek vandaag laden mislukt',
            error: e,
            stackTrace: stack,
          );
          return null;
        }),
      ]);

      final settings = results[0] as Map<String, dynamic>?;
      final dailyLogs = results[1] as List<Map<String, dynamic>>;
      final weeklyActivities = results[2] as List<Map<String, dynamic>>;
      final medConfigs = results[3] as List<Map<String, dynamic>>;
      final medSchedules = results[4] as List<Map<String, dynamic>>;
      final allMedicationIntake = results[5] as List<Map<String, dynamic>>;
      final todayDagboek = results[6] as Map<String, dynamic>?;

      String datumStr(DateTime d) =>
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

      // Indexeer eenmalig op datum voor O(1)-lookups in streak en gemiddelden.
      final dailyLogsByDate = <String, Map<String, dynamic>>{};
      for (final log in dailyLogs) {
        final d = log['date']?.toString();
        if (d != null) dailyLogsByDate.putIfAbsent(d, () => log);
      }
      final activitiesByDate = <String, List<Map<String, dynamic>>>{};
      for (final act in weeklyActivities) {
        final d = act['date']?.toString();
        if (d != null) (activitiesByDate[d] ??= []).add(act);
      }

      final todayStr = endDateStr;
      final todayLog = dailyLogsByDate[todayStr];
      final todayActs = activitiesByDate[todayStr] ?? const <Map<String, dynamic>>[];

      final medDates = <String>{};
      final genomenVandaag = <int>{};
      for (final row in allMedicationIntake) {
        final rawAantal = row['aantal_ingenomen'];
        final aantal = rawAantal is num
            ? rawAantal.toInt()
            : int.tryParse(rawAantal?.toString() ?? '') ?? 0;
        if (aantal <= 0) continue;
        final rowDate = row['date']?.toString() ?? '';
        if (rowDate.isNotEmpty) medDates.add(rowDate);
        if (rowDate == todayStr) {
          final rawId = row['medication_id'];
          final id = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
          if (id != null) genomenVandaag.add(id);
        }
      }

      final checkinTypesToday = <String>{};
      if (todayLog != null && ochtendGedaan(todayLog)) {
        checkinTypesToday.add('ochtend');
      }
      if (medDates.contains(todayStr)) checkinTypesToday.add('medicatie');
      if (todayDagboek != null) checkinTypesToday.add('dagboek');
      if (avondGedaan(todayActs, todayStr)) checkinTypesToday.add('avond');

      int streak = 0;
      for (int i = 0; i < 14; i++) {
        final d = now.subtract(Duration(days: i));
        final ds = datumStr(d);
        final dayTypes = <String>{};
        final dayLog = dailyLogsByDate[ds];
        if (dayLog != null && ochtendGedaan(dayLog)) {
          dayTypes.add('ochtend');
        }
        if (medDates.contains(ds)) dayTypes.add('medicatie');
        final dayActs = activitiesByDate[ds] ?? const <Map<String, dynamic>>[];
        if (avondGedaan(dayActs, ds)) {
          dayTypes.add('avond');
        }
        if (dayTypes.isNotEmpty) {
          streak++;
        } else {
          break;
        }
      }

      double? moodVan(Map<String, dynamic>? log) {
        final raw = log?['stemming_hoog'];
        final v = raw is num ? raw.toDouble() : double.tryParse(raw?.toString() ?? '');
        if (v == null || v < -5 || v > 5) return null;
        return v;
      }

      double? slaapVan(Map<String, dynamic>? log) {
        final raw = log?['sleep_hours'] ?? log?['uren_slaap'];
        final v = raw is num ? raw.toDouble() : double.tryParse(raw?.toString() ?? '');
        if (v == null || v <= 0) return null;
        return v;
      }

      double? gemiddelde(int vanDagen, int totDagen, double? Function(Map<String, dynamic>?) pick) {
        final waarden = <double>[];
        for (int i = vanDagen; i <= totDagen; i++) {
          final d = DateTime(now.year, now.month, now.day - i);
          final ds = datumStr(d);
          final v = pick(dailyLogsByDate[ds]);
          if (v != null) waarden.add(v);
        }
        if (waarden.length < 3) return null;
        return waarden.reduce((a, b) => a + b) / waarden.length;
      }

      final moodVandaag = moodVan(todayLog);
      final moodNu = gemiddelde(1, 7, moodVan);
      final slaapVandaag = slaapVan(todayLog);
      final slaapNu = gemiddelde(1, 7, slaapVan);

      final vandaagWeekdag = now.weekday;
      final verwachteMeds = <int>{};
      final genomenMeds = <int>{};
      for (final config in medConfigs) {
        final rawId = config['id'];
        final id = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
        if (id == null) continue;
        final gepland = medSchedules.any((s) {
          final rawMed = s['medication_id'];
          final medId = rawMed is int ? rawMed : int.tryParse(rawMed?.toString() ?? '');
          if (medId != id) return false;
          final dagen = (s['days_of_week']?.toString() ?? '1,2,3,4,5,6,7')
              .split(',')
              .map((x) => int.tryParse(x.trim()))
              .whereType<int>();
          return dagen.contains(vandaagWeekdag);
        });
        if (!gepland) continue;
        verwachteMeds.add(id);
        if (genomenVandaag.contains(id)) genomenMeds.add(id);
      }

      double totalSleep = 0;
      int sleepCount = 0;
      final sleepPerDay = <String, double>{};
      for (final log in dailyLogs) {
        final dateStr = log['date']?.toString();
        if (dateStr == null) continue;
        final rawSleep = log['sleep_hours'];
        final rawUren = log['uren_slaap'];
        double? sleep;
        if (rawSleep != null) {
          sleep = rawSleep is num ? rawSleep.toDouble() : double.tryParse(rawSleep.toString());
        }
        if (sleep == null || sleep <= 0) {
          sleep = rawUren is num ? rawUren.toDouble() : double.tryParse(rawUren?.toString() ?? '');
        }
        if (sleep != null && sleep > 0 && !sleepPerDay.containsKey(dateStr)) {
          sleepPerDay[dateStr] = sleep;
          totalSleep += sleep;
          sleepCount++;
        }
      }
      final avgSleep = sleepCount > 0 ? totalSleep / sleepCount : 0.0;
      _sleepPerDay = Map.of(sleepPerDay);

      final weekAgo = now.subtract(const Duration(days: 7));
      final weekAgoStr =
          '${weekAgo.year}-${weekAgo.month.toString().padLeft(2, '0')}-${weekAgo.day.toString().padLeft(2, '0')}';

      double periodSleep() {
        switch (_sleepPeriod) {
          case _SleepPeriod.yesterday:
            final yStr =
                '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
            final vandaag = sleepPerDay[yStr];
            if (vandaag != null) return vandaag;
            final y = now.subtract(const Duration(days: 1));
            final gisterenStr =
                '${y.year}-${y.month.toString().padLeft(2, '0')}-${y.day.toString().padLeft(2, '0')}';
            return sleepPerDay[gisterenStr] ?? 0.0;
          case _SleepPeriod.week:
            var total = 0.0;
            var n = 0;
            sleepPerDay.forEach((dateStr, hours) {
              if (dateStr.compareTo(weekAgoStr) >= 0) {
                total += hours;
                n++;
              }
            });
            return n > 0 ? total / n : 0.0;
          case _SleepPeriod.fourteenDays:
            return avgSleep;
        }
      }

      final periodAvg = periodSleep();

      double totalPScore = 0;
      int totalActivities = 0;
      for (final activity in weeklyActivities) {
        final actualTime = activity['actual_time'];
        final rawPScore = activity['p_score'];
        if (actualTime != null && rawPScore != null) {
          final int pScore = rawPScore is int ? rawPScore : int.tryParse(rawPScore.toString()) ?? 0;
          if (pScore > 0) {
            totalPScore += pScore;
            totalActivities++;
          }
        }
      }
      final stability = totalActivities > 0 ? (totalPScore / totalActivities / 5 * 100) : 0.0;

      if (mounted) {
        setState(() {
          _settings = settings;
          _sleepQuality = periodAvg;
          _rhythmStability = stability;
          _dailyLogs = dailyLogs;
          _srmActivitiesList = weeklyActivities;
          _moodVandaag = moodVandaag;
          _moodDelta = (moodVandaag != null && moodNu != null) ? moodVandaag - moodNu : null;
          _slaapVandaag = slaapVandaag;
          _slaapDelta = (slaapVandaag != null && slaapNu != null) ? slaapVandaag - slaapNu : null;
          _medTaken = genomenMeds.length;
          _medExpected = verwachteMeds.length;
          _weeklyLogs = dailyLogs;
          _checkinTypes = checkinTypesToday;
          _dagStreak = streak;
          _lastUpdated = DateTime.now();
          _isLoading = false;
        });
      }

      BipolarAlertService.instance.runAllChecks().then((alerts) {
        if (mounted) setState(() => _alerts = alerts);
      });
    } catch (e) {
      AppLogger.error('Dashboard _loadData error', error: e);
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _recomputeSleepValue() {
    final now = DateTime.now();
    String dateStr(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    double value;
    switch (_sleepPeriod) {
      case _SleepPeriod.yesterday:
        final vandaag = _sleepPerDay[dateStr(now)];
        value = vandaag ??
            _sleepPerDay[dateStr(now.subtract(const Duration(days: 1)))] ??
            0.0;
      case _SleepPeriod.week:
        final weekAgoStr = dateStr(now.subtract(const Duration(days: 7)));
        var total = 0.0;
        var n = 0;
        _sleepPerDay.forEach((date, hours) {
          if (date.compareTo(weekAgoStr) >= 0) {
            total += hours;
            n++;
          }
        });
        value = n > 0 ? total / n : 0.0;
      case _SleepPeriod.fourteenDays:
        var total = 0.0;
        _sleepPerDay.forEach((_, hours) => total += hours);
        value = _sleepPerDay.isNotEmpty ? total / _sleepPerDay.length : 0.0;
    }
    if (mounted) setState(() => _sleepQuality = value);
  }

  Future<void> _setupNotifications() async {
    if (!kIsWeb) {
      await NotificationHelper.instance.initialize();
    }
  }

  Future<void> _logout() async {
    AppLockGuard.isUnlocked = false;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  String _getGreeting(String name) {
    final l10n = AppLocalizations.of(context);
    final hour = DateTime.now().hour;
    if (hour < 6) return l10n.greetingNightMetNaam(name);
    if (hour < 12) return l10n.greetingMorningMetNaam(name);
    if (hour < 18) return l10n.greetingAfternoonMetNaam(name);
    return l10n.greetingEveningMetNaam(name);
  }

  String _formatLastUpdated(BuildContext context) {
    if (_lastUpdated == null) return '';
    final l10n = AppLocalizations.of(context);
    final diff = DateTime.now().difference(_lastUpdated!);
    if (diff.inSeconds < 60) return l10n.zojuistBijgewerkt;
    if (diff.inMinutes < 60) return l10n.minutenGeleden(diff.inMinutes);
    if (diff.inHours < 24) return l10n.urenGeleden(diff.inHours);
    return l10n.dagenGeleden(diff.inDays);
  }

  String _formatHours(double hours) {
    final totalMinutes = (hours * 60).round();
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    if (h > 0 && m > 0) return '${h}u ${m}m';
    if (h > 0) return '${h}u';
    return '${m}m';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_isLoading) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(
                  Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                AppLocalizations.of(context).laden,
                style: TextStyle(
                  fontSize: 14,
                  color: AppTheme.secondaryText(context),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final today = DateTime.now();
    final dateStr = DateFormat(
      'EEEE d MMMM',
      Localizations.localeOf(context).toString().split('_').first,
    ).format(today);
    final username =
        _settings?['username']?.toString() ??
        AppLocalizations.of(context).gebruikerFallback;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        titleSpacing: AppTheme.screenPadding,
        title: Text(
          'Ritme',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(lucideIcon('settings'), color: theme.colorScheme.onSurface),
            onPressed: () async {
              await Navigator.pushNamed(context, '/settings');
              _loadData();
            },
            tooltip: AppLocalizations.of(context).instellingen,
          ),
          PopupMenuButton<int>(
            icon: Icon(lucideIcon('moreVertical'), color: theme.colorScheme.onSurface),
            tooltip: AppLocalizations.of(context).meer,
            onSelected: (value) async {
              switch (value) {
                case 0: Navigator.pushNamed(context, '/statistics'); break;
                case 2: Navigator.pushNamed(context, '/weight'); break;
                case 3: Navigator.pushNamed(context, '/appointments'); break;
                case 4: Navigator.pushNamed(context, '/voortekenen'); break;
                case 5: Navigator.pushNamed(context, '/rapport'); break;
                case 6: Navigator.pushNamed(context, '/help'); break;
                case 8: Navigator.pushNamed(context, '/maandkalender'); break;
                case 7: _logout(); break;
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(value: 0, child: ListTile(leading: Icon(lucideIcon('barChart')), title: Text(AppLocalizations.of(context).statistieken), contentPadding: EdgeInsets.zero, dense: true)),
              PopupMenuItem(value: 8, child: ListTile(leading: Icon(lucideIcon('calendarDays')), title: Text(AppLocalizations.of(context).maandkalenderTitel), contentPadding: EdgeInsets.zero, dense: true)),
              const PopupMenuDivider(),
              PopupMenuItem(value: 2, child: ListTile(leading: Icon(lucideIcon('scale')), title: Text(AppLocalizations.of(context).gewicht), contentPadding: EdgeInsets.zero, dense: true)),
              PopupMenuItem(value: 3, child: ListTile(leading: Icon(lucideIcon('calendarDays')), title: Text(AppLocalizations.of(context).afspraken), contentPadding: EdgeInsets.zero, dense: true)),
              PopupMenuItem(value: 4, child: ListTile(leading: Icon(lucideIcon('alertTriangle')), title: Text(AppLocalizations.of(context).voortekenen), contentPadding: EdgeInsets.zero, dense: true)),
              PopupMenuItem(value: 5, child: ListTile(leading: Icon(lucideIcon('fileText')), title: Text(AppLocalizations.of(context).rapport), contentPadding: EdgeInsets.zero, dense: true)),
              PopupMenuItem(value: 6, child: ListTile(leading: Icon(lucideIcon('helpCircle')), title: Text(AppLocalizations.of(context).gebruiksaanwijzing), contentPadding: EdgeInsets.zero, dense: true)),
              const PopupMenuDivider(),
              PopupMenuItem(value: 7, child: ListTile(leading: Icon(lucideIcon('logOut'), color: AppTheme.error), title: Text(AppLocalizations.of(context).uitloggen, style: TextStyle(color: AppTheme.error)), contentPadding: EdgeInsets.zero, dense: true)),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadData,
        child: SafeArea(
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildGreetingCard(username, dateStr, isDark),
                const SizedBox(height: 12),
                VandaagStrip(
                  voetnoot: (_moodDelta == null && _slaapDelta == null)
                      ? null
                      : AppLocalizations.of(context).verschilVorigeWeek,
                  items: [
                  VandaagItem(
                    icon: Icons.mood_rounded,
                    label: AppLocalizations.of(context).stemming,
                    value: _moodVandaag == null
                        ? '–'
                        : RapportStrings.fmt1(_moodVandaag!),
                    delta: _moodDelta == null
                        ? null
                        : _moodDelta!.abs() < 0.05
                            ? '0.0'
                            : '${_moodDelta! > 0 ? '↑' : '↓'} ${RapportStrings.fmt1(_moodDelta!.abs())}',
                    onTap: () => Navigator.pushNamed(context, '/statistics'),
                  ),
                  VandaagItem(
                    icon: Icons.bedtime_rounded,
                    label: AppLocalizations.of(context).slaap,
                    value: _slaapVandaag == null
                        ? '–'
                        : _formatHours(_slaapVandaag!),
                    delta: _slaapDelta == null
                        ? null
                        : _slaapDelta!.abs() < 0.05
                            ? '0.0'
                            : '${_slaapDelta! > 0 ? '↑' : '↓'} ${RapportStrings.fmt1(_slaapDelta!.abs())}',
                    onTap: () => Navigator.pushNamed(context, '/sleep-detail'),
                  ),
                  VandaagItem(
                    icon: Icons.medication_rounded,
                    label: AppLocalizations.of(context).medicatie,
                    value: _medExpected == 0 ? '–' : '$_medTaken/$_medExpected',
                    delta: null,
                    onTap: () => Navigator.pushNamed(context, '/medication'),
                  ),
                ]),
                const SizedBox(height: 24),
                if (_alerts.isNotEmpty) ...[
                  ..._alerts.map((alert) => _buildAlertCard(alert, theme)),
                  const SizedBox(height: 16),
                ],
                _buildTodayHeader(),
                const SizedBox(height: 8),
                _buildWeekStrip(),
                const SizedBox(height: 12),
                _buildTaskGrid(),
                const SizedBox(height: 16),
                _buildSecondaryActions(),
                const SizedBox(height: 24),
                _buildOverviewHeader(),
                const SizedBox(height: 12),
                _StaggeredCard(
                  animation: _cardAnimations[6],
                  child: _buildMetricCard(
                    context,
                    icon: lucideIcon('bedDouble'),
                    title: AppLocalizations.of(context).slaapduurLabel,
                    value: _sleepQuality > 0 ? _formatHours(_sleepQuality) : null,
                    emptyValue: AppLocalizations.of(context).nogNietGelogdVandaag,
                    emptyHint: AppLocalizations.of(context).slaapVerbeterStemming,
                    color: AppTheme.accentOn(Theme.of(context).brightness),
                    route: '/sleep-detail',
                    isEmpty: _sleepQuality <= 0,
                    sparkline: _slaapSparkline(),
                    footer: _SleepPeriodSwitch(
                      selected: _sleepPeriod,
                      onChanged: (p) {
                        HapticFeedback.selectionClick();
                        setState(() {
                          _sleepPeriod = p;
                          _recomputeSleepValue();
                        });
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                _StaggeredCard(
                  animation: _cardAnimations[7],
                  child: _buildMetricCard(
                    context,
                    icon: lucideIcon('activity'),
                    title: AppLocalizations.of(context).srtScore,
                    value: _rhythmStability > 0 ? '${_rhythmStability.round()}%' : null,
                    emptyValue: AppLocalizations.of(context).logVandaagOmTeZien,
                    subtitle: _rhythmStability > 0 ? _getSrtLabel(_rhythmStability, context) : null,
                    emptyHint: AppLocalizations.of(context).srtTooltip,
                    color: _getSrtColor(_rhythmStability),
                    route: '/rhythm-detail',
                    isEmpty: _rhythmStability <= 0,
                    sparkline: _srtSparkline(),
                  ),
                ),
                const SizedBox(height: 10),
                _StaggeredCard(
                  animation: _cardAnimations[8],
                  child: _buildMetricCard(
                    context,
                    icon: lucideIcon('smile'),
                    title: AppLocalizations.of(context).stemmingTrend,
                    value: _stemmingGemiddelde == null
                        ? null
                        : RapportStrings.fmtMood(_stemmingGemiddelde!),
                    subtitle: _stemmingGemiddelde == null
                        ? null
                        : AppLocalizations.of(context).gemiddeldeStemmingLabel,
                    emptyValue: AppLocalizations.of(context).nogGeenStemmingData,
                    emptyHint: AppLocalizations.of(context).voegMinimaal2LogsToe,
                    color: AppTheme.accentOn(Theme.of(context).brightness),
                    route: '/statistics',
                    isEmpty: _stemmingGemiddelde == null,
                    sparkline: stemmingSparklineWaarden(_weeklyLogs),
                    sparklineNulLijn: true,
                  ),
                ),
                const SizedBox(height: 24),
                _StaggeredCard(
                  animation: _cardAnimations[9],
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            AppLocalizations.of(context).stemmingTrend,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Semantics(
                        label: AppLocalizations.of(context).stemmingTrend,
                        child: Container(
                          height: 200,
                          decoration: AppTheme.cardDecoration(context),
                          clipBehavior: Clip.antiAlias,
                          child: WeeklyMoodChart(logs: _weeklyLogs),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                _StaggeredCard(
                  animation: _cardAnimations[10],
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            AppLocalizations.of(context).slaapTrend,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Semantics(
                        label: AppLocalizations.of(context).slaapTrend,
                        child: Container(
                          height: 200,
                          decoration: AppTheme.cardDecoration(context),
                          clipBehavior: Clip.antiAlias,
                          child: WeeklySleepChart(slaapPerDag: _sleepPerDay),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: 0,
        height: 68,
        backgroundColor: theme.colorScheme.surface,
        indicatorColor: theme.colorScheme.primary.withValues(alpha: 0.16),
        onDestinationSelected: (index) async {
          HapticFeedback.selectionClick();
          switch (index) {
            case 0:
              return;
            case 1:
              await Navigator.pushNamed(context, '/medication');
              if (mounted) _loadData();
              break;
            case 2:
              await Navigator.pushNamed(context, '/statistics');
              if (mounted) _loadData();
              break;
            case 3:
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => DagboekScreen(initialDate: _initialDateArg),
                ),
              );
              if (mounted) _loadData();
              break;
          }
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.today_outlined),
            selectedIcon: const Icon(Icons.today_rounded),
            label: AppLocalizations.of(context).vandaag,
          ),
          NavigationDestination(
            icon: const Icon(Icons.medication_outlined),
            selectedIcon: const Icon(Icons.medication_rounded),
            label: AppLocalizations.of(context).medicatie,
          ),
          NavigationDestination(
            icon: const Icon(Icons.bar_chart_outlined),
            selectedIcon: const Icon(Icons.bar_chart_rounded),
            label: AppLocalizations.of(context).statistieken,
          ),
          NavigationDestination(
            icon: const Icon(Icons.book_outlined),
            selectedIcon: const Icon(Icons.book_rounded),
            label: AppLocalizations.of(context).dagboek,
          ),
        ],
      ),
    );
  }


  void _updateState(VoidCallback fn) => setState(fn);
}
