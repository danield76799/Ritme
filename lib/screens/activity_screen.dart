import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import '../theme/app_theme.dart';
import '../service_locator.dart';
import '../widgets/datum_navigator.dart';
import '../utils/logger.dart';
import '../generated/l10n/app_localizations.dart';

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  DateTime _geselecteerdeDatum = DateTime.now();

  // Sleep data
  String? _bedTime;
  String? _wakeTime;
  int _awakeMinutes = 0;
  double? _calculatedSleepHours;

  String get _formattedDate {
    return '${_geselecteerdeDatum.year}-${_geselecteerdeDatum.month.toString().padLeft(2, '0')}-${_geselecteerdeDatum.day.toString().padLeft(2, '0')}';
  }

  late List<Map<String, dynamic>> _activiteiten;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final l10n = AppLocalizations.of(context);
    _activiteiten = [
      {'dbType': 'Opstaan', 'naam': l10n.rhythmOpstaan, 'richttijd': null, 'werkelijke_tijd': null, 'p_score': 0, 'icoon': Icons.wb_sunny_outlined},
      {'dbType': 'Eerste contact', 'naam': l10n.rhythmEersteContact, 'richttijd': null, 'werkelijke_tijd': null, 'p_score': 0, 'icoon': Icons.person_outline},
      {'dbType': 'Werk / Hobby', 'naam': l10n.rhythmWerkHobby, 'richttijd': null, 'werkelijke_tijd': null, 'p_score': 0, 'icoon': Icons.work_outline},
      {'dbType': 'Avondeten', 'naam': l10n.rhythmAvondeten, 'richttijd': null, 'werkelijke_tijd': null, 'p_score': 0, 'icoon': Icons.restaurant_outlined},
      {'dbType': 'Naar bed', 'naam': l10n.rhythmNaarBed, 'richttijd': null, 'werkelijke_tijd': null, 'p_score': 0, 'icoon': Icons.bedtime_outlined},
    ];
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      AppLogger.debug('_loadData: step 1 - getSettings');
      final settings = await db.getSettings();
      if (settings != null) {
        _activiteiten[0]['richttijd'] = _parseTimeOfDay(settings['target_opstaan']);
        _activiteiten[1]['richttijd'] = _parseTimeOfDay(settings['target_contact']);
        _activiteiten[2]['richttijd'] = _parseTimeOfDay(settings['target_werk']);
        _activiteiten[3]['richttijd'] = _parseTimeOfDay(settings['target_eten']);
        _activiteiten[4]['richttijd'] = _parseTimeOfDay(settings['target_slapen']);
      }

      AppLogger.debug('_loadData: step 2 - getSrmActivities');
      final activities = await db.getSrmActivities(_formattedDate);

      for (var activity in activities) {
        final index = _activiteiten.indexWhere((a) => a['dbType'] == activity['activity_type']);
        if (index != -1) {
          _activiteiten[index]['werkelijke_tijd'] = _parseTimeOfDay(activity['actual_time']?.toString());
          dynamic rawPScore = activity['p_score'];
          int pScore;
          if (rawPScore is int) {
            pScore = rawPScore;
          } else if (rawPScore is String) {
            pScore = int.tryParse(rawPScore) ?? 0;
          } else {
            pScore = 0;
          }
          _activiteiten[index]['p_score'] = pScore;
        }
      }

      // Load sleep data
      AppLogger.debug('_loadData: step 3 - getSleepLog');
      final sleepLog = await db.getSleepLog(_formattedDate);
      if (sleepLog != null) {
        setState(() {
          _bedTime = sleepLog['bed_time']?.toString();
          _wakeTime = sleepLog['wake_time']?.toString();

          // Veilig parsen van awake_minutes (kan int, String, of null zijn)
          final rawAwake = sleepLog['awake_minutes'];
          if (rawAwake is int) {
            _awakeMinutes = rawAwake;
          } else if (rawAwake is String) {
            _awakeMinutes = int.tryParse(rawAwake) ?? 0;
          } else {
            _awakeMinutes = 0;
          }

          // Veilig parsen van sleep_hours (kan double, int, String, of null zijn)
          final rawSleepHours = sleepLog['sleep_hours'];
          if (rawSleepHours is double) {
            _calculatedSleepHours = rawSleepHours;
          } else if (rawSleepHours is int) {
            _calculatedSleepHours = rawSleepHours.toDouble();
          } else if (rawSleepHours is String) {
            _calculatedSleepHours = double.tryParse(rawSleepHours);
          } else {
            _calculatedSleepHours = null;
          }
        });

        // Pre-fill "Opstaan" activity with wake time if sleep log exists
        final wakeTimeStr = sleepLog['wake_time']?.toString();
        if (wakeTimeStr != null && wakeTimeStr.isNotEmpty) {
          _activiteiten[0]['werkelijke_tijd'] = _parseTimeOfDay(wakeTimeStr);
          // Bereken p_score op basis van target vs actual time
          final targetTijd = _activiteiten[0]['richttijd'];
          final targetTijdStr = targetTijd is TimeOfDay
              ? '${targetTijd.hour.toString().padLeft(2, '0')}:${targetTijd.minute.toString().padLeft(2, '0')}'
              : (targetTijd as String?);
          if (targetTijdStr != null && targetTijdStr != '--:--') {
            final diff = _berekenTijdVerschil(targetTijdStr, wakeTimeStr);
            _activiteiten[0]['p_score'] = _berekenPScore(diff);
          } else {
            _activiteiten[0]['p_score'] = 3; // Geen target, markeer als OK
          }
        }

        // Pre-fill "Naar bed" activity with bed time from the sleep log —
        // zelfde koppeling als Opstaan, zodat slaapdata de SRM-kaarten vult.
        final bedTimeStr = sleepLog['bed_time']?.toString();
        if (bedTimeStr != null && bedTimeStr.isNotEmpty &&
            _activiteiten[4]['werkelijke_tijd'] == null) {
          _activiteiten[4]['werkelijke_tijd'] = _parseTimeOfDay(bedTimeStr);
          final targetTijd = _activiteiten[4]['richttijd'];
          final targetTijdStr = targetTijd is TimeOfDay
              ? '${targetTijd.hour.toString().padLeft(2, '0')}:${targetTijd.minute.toString().padLeft(2, '0')}'
              : (targetTijd as String?);
          if (targetTijdStr != null && targetTijdStr != '--:--') {
            final diff = _berekenTijdVerschil(targetTijdStr, bedTimeStr);
            _activiteiten[4]['p_score'] = _berekenPScore(diff);
          } else {
            _activiteiten[4]['p_score'] = 3; // Geen target, markeer als OK
          }
        }
      }
    } catch (e, stackTrace) {
      AppLogger.error('Failed to load activity data', error: e, stackTrace: stackTrace);
      AppLogger.error('Stack line context: date=$_formattedDate, activiteiten[0]=${_activiteiten[0]}');
      if (mounted) {
        // Toon de runtime exception in de snackbar zodat we de oorzaak kunnen
        // zien zonder adb logcat. Na debug kan dit terug naar de generieke melding.
        final detail = e.toString();
        final shortDetail = detail.length > 120 ? '${detail.substring(0, 120)}…' : detail;
        setState(() {
          _errorMessage = 'Kon activiteitengegevens niet laden: $shortDetail';
        });
      }
    }

    if (mounted) setState(() => _isLoading = false);
  }

  void _onDatumVeranderd(DateTime nieuweDatum) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final selected = DateTime(nieuweDatum.year, nieuweDatum.month, nieuweDatum.day);
    
    if (selected.isAfter(today)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).jeKuntGeenActiviteiten),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
        ),
      );
      return;
    }
    
    setState(() {
      _geselecteerdeDatum = nieuweDatum;
      _isLoading = true;
      _bedTime = null;
      _wakeTime = null;
      _awakeMinutes = 0;
      _calculatedSleepHours = null;
      final l10n = AppLocalizations.of(context);
      _activiteiten = [
        {'dbType': 'Opstaan', 'naam': l10n.rhythmOpstaan, 'richttijd': null, 'werkelijke_tijd': null, 'p_score': 0, 'icoon': Icons.wb_sunny_outlined},
        {'dbType': 'Eerste contact', 'naam': l10n.rhythmEersteContact, 'richttijd': null, 'werkelijke_tijd': null, 'p_score': 0, 'icoon': Icons.person_outline},
        {'dbType': 'Werk / Hobby', 'naam': l10n.rhythmWerkHobby, 'richttijd': null, 'werkelijke_tijd': null, 'p_score': 0, 'icoon': Icons.work_outline},
        {'dbType': 'Avondeten', 'naam': l10n.rhythmAvondeten, 'richttijd': null, 'werkelijke_tijd': null, 'p_score': 0, 'icoon': Icons.restaurant_outlined},
        {'dbType': 'Naar bed', 'naam': l10n.rhythmNaarBed, 'richttijd': null, 'werkelijke_tijd': null, 'p_score': 0, 'icoon': Icons.bedtime_outlined},
      ];
    });
    _loadData();
  }

  TimeOfDay? _parseTimeOfDay(String? timeStr) {
    if (timeStr == null || timeStr.isEmpty) return null;
    try {
      final parts = timeStr.split(':');
      return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
    } catch (e) {
      return null;
    }
  }

  // Bereken tijdsverschil in minuten tussen twee tijden (HH:MM format)
  int _berekenTijdVerschil(String targetTime, String actualTime) {
    final targetParts = targetTime.split(':');
    final actualParts = actualTime.split(':');
    
    if (targetParts.length < 2 || actualParts.length < 2) return 0;
    
    final targetMinutes = (int.tryParse(targetParts[0]) ?? 0) * 60 + (int.tryParse(targetParts[1]) ?? 0);
    final actualMinutes = (int.tryParse(actualParts[0]) ?? 0) * 60 + (int.tryParse(actualParts[1]) ?? 0);
    
    return (actualMinutes - targetMinutes).abs();
  }
  
  // Bereken p-score op basis van tijdsverschil in minuten
  int _berekenPScore(int diffMinutes) {
    // P-score berekening volgens officiële SRM methode (IPSRT):
    // 5 punten = binnen 15 minuten
    // 4 punten = binnen 30 minuten
    // 3 punten = binnen 45 minuten (cutoff)
    // 2 punten = binnen 60 minuten
    // 1 punt = meer dan 60 minuten
    // 0 punten = geen activiteit
    if (diffMinutes <= 15) return 5;
    if (diffMinutes <= 30) return 4;
    if (diffMinutes <= 45) return 3;
    if (diffMinutes <= 60) return 2;
    return 1; // Meer dan 60 min maar wel gedaan
  }

  String _formatTijd(TimeOfDay? tijd) {
    if (tijd == null) return '--:--';
    return '${tijd.hour.toString().padLeft(2, '0')}:${tijd.minute.toString().padLeft(2, '0')}';
  }

  Color _getScoreColor(int score) {
    if (score >= 3) return Colors.green;
    if (score >= 2) return Colors.orange;
    if (score >= 1) return Colors.red.shade400;
    return Colors.grey;
  }

  Future<void> _toggleActivity(int index) async {
    try {
      final activity = _activiteiten[index];
      // DB operations and comparisons use the stable Dutch `dbType` key;
      // `naam` is only the localized display label.
      final String name = activity['dbType']?.toString() ?? activity['naam'].toString();
      
      String timeStr;
      int currentScore;
      dynamic rawScore = activity['p_score'];
      if (rawScore is int) {
        currentScore = rawScore;
      } else if (rawScore is String) {
        currentScore = int.tryParse(rawScore) ?? 0;
      } else {
        currentScore = 0;
      }
      
      // "Opstaan" en "Naar bed" lopen via de Slaap-sectie: als er al
      // slaapdata is, niet opnieuw vragen maar doorverwijzen. Anders
      // dubbele invoer voor hetzelfde gegeven.
      if ((name == 'Opstaan' || name == 'Naar bed') &&
          (_bedTime != null || _wakeTime != null)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                name == 'Opstaan'
                    ? AppLocalizations.of(context).opstaanViaSlaapInvoer
                    : AppLocalizations.of(context).naarBedViaSlaapInvoer,
              ),
              backgroundColor: Theme.of(context).colorScheme.primary,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
              duration: const Duration(seconds: 2),
            ),
          );
        }
        return;
      }

      // For "Opstaan", use wake_time from sleep log if available (skip time picker)
      if (name == 'Opstaan' && _wakeTime != null && _wakeTime!.isNotEmpty) {
        timeStr = _wakeTime!;
        // Toggle the score only
        int newScore = currentScore == 0 ? 1 : 0;
        await db.insertSrmActivity(_formattedDate, name, timeStr, newScore, null);
        _loadData();
        return;
      }
      
      // For other activities or if no wake_time, show time picker
      final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.now(),
        builder: (context, child) {
          return MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          );
        },
      );
      
      if (picked == null) return;
      
      timeStr = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';

      // Bereken p_score op basis van target vs actual time
      final targetTijd = activity['richttijd'];
      // targetTijd is een TimeOfDay?; converteer naar "HH:MM" string voor de DB
      final targetTijdStr = targetTijd is TimeOfDay
          ? '${targetTijd.hour.toString().padLeft(2, '0')}:${targetTijd.minute.toString().padLeft(2, '0')}'
          : (targetTijd as String?);
      int newScore;
      if (targetTijdStr != null && targetTijdStr != '--:--') {
        final diff = _berekenTijdVerschil(targetTijdStr, timeStr);
        newScore = _berekenPScore(diff);
      } else {
        newScore = currentScore == 0 ? 3 : 0; // Toggle als er geen target is (3=OK)
      }

      await db.insertSrmActivity(_formattedDate, name, timeStr, newScore, null, targetTime: targetTijdStr);

      _loadData();
    } catch (e, stackTrace) {
      AppLogger.error('Failed to toggle activity', error: e, stackTrace: stackTrace);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).konActiviteitOpslaanProbeer),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
          ),
        );
      }
    }
  }

  String _formatSleepDuration(BuildContext context, double hours) {
    final l10n = AppLocalizations.of(context);
    final totalMinutes = (hours * 60).round();
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    if (h > 0 && m > 0) return l10n.slaapUrenMinuten(h, m);
    if (h > 0) return l10n.slaapUren(h);
    return l10n.slaapMinuten(m);
  }


  Future<void> _setBedTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _parseTimeOfDay(_bedTime) ?? const TimeOfDay(hour: 22, minute: 0),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    
    if (picked != null) {
      setState(() {
        _bedTime = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      });
      _saveSleepData();
    }
  }

  Future<void> _setWakeTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _parseTimeOfDay(_wakeTime) ?? const TimeOfDay(hour: 7, minute: 0),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    
    if (picked != null) {
      setState(() {
        _wakeTime = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      });
      _saveSleepData();
    }
  }

  Future<void> _setAwakeTime() async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (BuildContext context) {
        return Container(
          height: 300,
          color: Theme.of(context).colorScheme.surface,
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: Theme.of(context).colorScheme.primary,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(AppLocalizations.of(context).annuleer, style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: 16)),
                    ),
                    Text(
                      AppLocalizations.of(context).wakkerGelegen,
                      style: TextStyle(color: Theme.of(context).colorScheme.onPrimary),
                    ),
                    TextButton(
                      onPressed: () {
                        // _awakeMinutes is already updated by onChanged callbacks
                        _saveSleepData();
                        Navigator.pop(context);
                      },
                      child: Text(AppLocalizations.of(context).klaar, style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: 16, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: Colors.grey),
              Expanded(
                child: _AwakeTimePicker(
                  initialMinutes: _awakeMinutes,
                  onChanged: (minutes) {
                    setState(() {
                      _awakeMinutes = minutes;
                    });
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _saveSleepData() async {
    if (_bedTime != null && _wakeTime != null) {
      final sleepHours = _calculateSleepHours(_bedTime!, _wakeTime!, _awakeMinutes);
      setState(() {
        _calculatedSleepHours = sleepHours;
      });
      
      await db.insertSleepLog(_formattedDate, _bedTime!, _wakeTime!, _awakeMinutes);

      // Also update daily log with calculated sleep hours and awake minutes
      // (merge-preserving: upsertDailyLog vervangt de rij — bestaande
      //  stemming/overige velden moeten blijven staan)
      final existingLog = await db.getDailyLog(_formattedDate);
      final dailyLog = existingLog != null ? Map<String, dynamic>.from(existingLog) : <String, dynamic>{};
      dailyLog['date'] = _formattedDate;
      dailyLog['uren_slaap'] = sleepHours;
      dailyLog['awake_minutes'] = _awakeMinutes;
      await db.upsertDailyLog(dailyLog);
      
      // Also save "Opstaan" activity with wake_time (auto-completed)
      if (_wakeTime != null) {
        // Bereken p_score op basis van target vs actual wake time
        final targetTijd = _activiteiten[0]['richttijd'];
        int pScore = 1; // Default als er geen target is
        if (targetTijd != null && targetTijd != '--:--') {
          final diff = _berekenTijdVerschil(targetTijd, _wakeTime!);
          pScore = _berekenPScore(diff);
        }
        await db.insertSrmActivity(_formattedDate, 'Opstaan', _wakeTime!, pScore, null);
      }

      // Ook de "Naar bed"-SRM-kaart automatisch koppelen aan de slaap-invoer:
      // bedtijd hoort 1x ingevoerd te worden (bij Slaap), niet 2x (ook bij SRM).
      if (_bedTime != null) {
        final targetTijd = _activiteiten[4]['richttijd'];
        int pScore = 1; // Default als er geen target is
        if (targetTijd != null && targetTijd != '--:--') {
          final targetTijdStr = targetTijd is TimeOfDay
              ? '${targetTijd.hour.toString().padLeft(2, '0')}:${targetTijd.minute.toString().padLeft(2, '0')}'
              : (targetTijd as String?);
          if (targetTijdStr != null && targetTijdStr != '--:--') {
            final diff = _berekenTijdVerschil(targetTijdStr, _bedTime!);
            pScore = _berekenPScore(diff);
          }
        }
        await db.insertSrmActivity(_formattedDate, 'Naar bed', _bedTime!, pScore, null);
      }
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).slaapduurMetUren(_formatSleepDuration(context, sleepHours))),
            backgroundColor: Theme.of(context).colorScheme.primary,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  double _calculateSleepHours(String bedTime, String wakeTime, int awakeMinutes) {
    try {
      final bedParts = bedTime.split(':');
      final wakeParts = wakeTime.split(':');
      
      int bedHour = int.parse(bedParts[0]);
      int bedMinute = int.parse(bedParts[1]);
      int wakeHour = int.parse(wakeParts[0]);
      int wakeMinute = int.parse(wakeParts[1]);
      
      int bedMinutes = bedHour * 60 + bedMinute;
      int wakeMinutes = wakeHour * 60 + wakeMinute;
      
      if (wakeMinutes < bedMinutes) {
        wakeMinutes += 24 * 60;
      }
      
      int totalMinutes = wakeMinutes - bedMinutes - awakeMinutes;
      return totalMinutes / 60.0;
    } catch (e) {
      return 0.0;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          AppLocalizations.of(context).activiteitEnSlaapTitel,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
        ),
        elevation: 0,
        iconTheme: IconThemeData(color: Theme.of(context).colorScheme.onSurface),
      ),
      body: Column(
        children: [
          Container(
            color: Theme.of(context).colorScheme.surface,
            child: DatumNavigator(
              geselecteerdeDatum: _geselecteerdeDatum,
              onDatumVeranderd: _onDatumVeranderd,
            ),
          ),
          Expanded(
            child: _isLoading
                ? Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary))
                : _errorMessage != null
                    ? _buildErrorState()
                    : ListView(
                        padding: const EdgeInsets.all(12),
                        children: [
                          // Sleep section
                          _buildSectionHeader(AppLocalizations.of(context).slaapSectie),
                          _buildSleepCard(),
                          const SizedBox(height: 24),
                          
                          // Activities section
                          _buildSectionHeader(AppLocalizations.of(context).sociaalRitmeMeter),
                          ..._activiteiten.asMap().entries.map((entry) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _buildCompactActivityCard(entry.key),
                            );
                          }),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 24,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).textTheme.bodyMedium?.color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSleepCard() {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: AppTheme.cardBorder(context),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Sleep hours display
          if (_calculatedSleepHours != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppTheme.smallRadius),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.nights_stay, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    _formatSleepDuration(context, _calculatedSleepHours!),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          if (_calculatedSleepHours != null) const SizedBox(height: 16),
          
          // Bed time
          _buildSleepTimeField(
            context,
            AppLocalizations.of(context).naarBedGegaan,
            _bedTime ?? AppLocalizations.of(context).tikOmTijdInTeStellen,
            Icons.bedtime,
            _setBedTime,
          ),
          const SizedBox(height: 12),
          
          // Wake time
          _buildSleepTimeField(
            context,
            AppLocalizations.of(context).opgestaan,
            _wakeTime ?? AppLocalizations.of(context).tikOmTijdInTeStellen,
            Icons.wb_sunny,
            _setWakeTime,
          ),
          const SizedBox(height: 12),
          
          // Awake time
          _buildSleepTimeField(
            context,
            AppLocalizations.of(context).wakkerGelegen,
            _formatAwakeTime(context),
            Icons.access_time,
            _setAwakeTime,
          ),
        ],
      ),
    );
  }

  String _formatAwakeTime(BuildContext context) {
    if (_awakeMinutes == 0) return AppLocalizations.of(context).tikOmTijdInTeStellen;
    final hours = _awakeMinutes ~/ 60;
    final mins = _awakeMinutes % 60;
    if (hours > 0 && mins > 0) return '${hours}u ${mins}m';
    if (hours > 0) return '${hours}u';
    return '${mins}m';
  }

  Widget _buildSleepTimeField(BuildContext context, String label, String value, IconData icon, VoidCallback onTap) {
    final hasValue = value != AppLocalizations.of(context).tikOmTijdInTeStellen;
    
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.smallRadius),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: hasValue ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.05) : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(AppTheme.smallRadius),
          border: Border.all(
            color: hasValue ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.3) : Colors.grey.shade300,
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                // Accent als achtergrond met een icoon erop: gebruik de
                // brightness-aware teal, anders haalt wit op #4FB2C1 maar
                // 2.48:1 in light mode.
                color: hasValue
                    ? AppTheme.accentOn(Theme.of(context).brightness)
                    : Colors.grey.shade600,
                borderRadius: BorderRadius.circular(AppTheme.smallRadius),
              ),
              child: Icon(icon, size: 18,
                  color: Theme.of(context).colorScheme.onPrimary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).textTheme.bodyMedium?.color,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: hasValue ? FontWeight.w600 : FontWeight.normal,
                      color: hasValue ? AppTheme.primaryText(context) : AppTheme.placeholderText(context),
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: Colors.grey.shade400,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 48, color: AppTheme.danger(context)),
          const SizedBox(height: 12),
          Text(
            _errorMessage!,
            style: TextStyle(fontSize: 16, color: Colors.red[600]),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh),
            label: Text(AppLocalizations.of(context).opnieuwProberen),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactActivityCard(int index) {
    final activity = _activiteiten[index];
    String naam = activity['naam'];
    IconData icoon = activity['icoon'] ?? Icons.circle;
    TimeOfDay? richtTijd = activity['richttijd'];
    TimeOfDay? werkTijd = activity['werkelijke_tijd'];
    int pScore;
    dynamic rawScore = activity['p_score'];
    if (rawScore is int) {
      pScore = rawScore;
    } else if (rawScore is String) {
      pScore = int.tryParse(rawScore) ?? 0;
    } else {
      pScore = 0;
    }
    bool isDone = werkTijd != null;

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.smallRadius),
        border: Border.all(
          color: isDone ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.3) : Colors.grey.shade100,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _toggleActivity(index),
          borderRadius: BorderRadius.circular(AppTheme.smallRadius),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: isDone ? Theme.of(context).colorScheme.primary : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(AppTheme.smallRadius),
                  ),
                  child: Icon(
                    icoon,
                    size: 20,
                    color: isDone ? Colors.white : Colors.grey.shade500,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        naam,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: isDone ? AppTheme.primaryText(context) : AppTheme.mutedText(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          if (richtTijd != null) ...[
                            Icon(Icons.schedule, size: 12, color: Theme.of(context).colorScheme.outline),
                            const SizedBox(width: 4),
                            Text(
                              _formatTijd(richtTijd),
                              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
                            ),
                          ],
                          if (werkTijd != null) ...[
                            const SizedBox(width: 8),
                            Icon(Icons.check_circle, size: 12, color: Theme.of(context).colorScheme.primary),
                            const SizedBox(width: 4),
                            Text(
                              _formatTijd(werkTijd),
                              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w500),
                            ),
                          ] else ...[
                            const SizedBox(width: 8),
                            Icon(Icons.touch_app, size: 12, color: Theme.of(context).colorScheme.outline),
                            const SizedBox(width: 4),
                            Text(
                              AppLocalizations.of(context).tikOmTijdInTeStellen,
                              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline, fontStyle: FontStyle.italic),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _getScoreColor(pScore).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'P$pScore',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _getScoreColor(pScore),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


class _AwakeTimePicker extends StatefulWidget {
  final int initialMinutes;
  final Function(int) onChanged;

  const _AwakeTimePicker({
    required this.initialMinutes,
    required this.onChanged,
  });

  @override
  State<_AwakeTimePicker> createState() => _AwakeTimePickerState();
}

class _AwakeTimePickerState extends State<_AwakeTimePicker> {
  late final FixedExtentScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = FixedExtentScrollController(
      initialItem: (widget.initialMinutes ~/ 15).clamp(0, 16),
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPicker(
      itemExtent: 40,
      scrollController: _scrollController,
      onSelectedItemChanged: (index) {
        widget.onChanged(index * 15);
      },
      backgroundColor: Theme.of(context).colorScheme.surface,
      children: List.generate(17, (index) {
        // Max 4 uur (240 min): indices 0..16 * 15 min. Bewust afgekapt — een
        // langere periode wakker gelegen past niet in een 12-uurs slaapvenster
        // en duidt op een invoerfout.
        final minutes = index * 15;
        final hours = minutes ~/ 60;
        final mins = minutes % 60;
        String label;
        if (hours > 0 && mins > 0) {
          label = '${hours}u ${mins}m';
        } else if (hours > 0) {
          label = '${hours}u';
        } else {
          label = '${mins}m';
        }
        return Center(
          child: Text(
            label,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 20),
          ),
        );
      }),
    );
  }
}
