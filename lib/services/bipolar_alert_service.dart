import '../service_locator.dart';
import '../utils/logger.dart';
import '../utils/notif_strings.dart';

/// Service for detecting patterns and generating alerts for bipolar disorder
class BipolarAlertService {
  static final BipolarAlertService instance = BipolarAlertService._();
  BipolarAlertService._();

  /// Check sleep baseline deviation — #1 warning sign for mania
  Future<SleepAlert?> checkSleepBaseline() async {
    try {
      final dailyLogs = await db.getDailyLogs();
      if (dailyLogs.length < 7) return null;

      final now = DateTime.now();

      // De laatste nacht bepalen: het log van vandaag heeft voorrang op dat
      // van gisteren. De logs staan oplopend gesorteerd (oudste eerst), dus
      // zonder deze vergelijking won de één-na-laatste nacht — de nacht
      // waarvan je de ochtend-check-in van vanochtend net hebt ingevuld zou
      // dan worden genegeerd.
      double lastNightSleep = 0;
      DateTime? lastNightDate;
      int lastNightDaysAgo = 99;

      // De nachten waarop de baseline steunt: datum -> uren.
      final slaapPerDatum = <DateTime, double>{};

      for (var log in dailyLogs) {
        final dateStr = log['date']?.toString();
        if (dateStr == null) continue;
        try {
          final logDate = DateTime.parse(dateStr);
          final daysAgo = now.difference(logDate).inDays;
          final sleep = _extractSleep(log);
          if (sleep <= 0) continue;

          if (daysAgo <= 1 && daysAgo < lastNightDaysAgo) {
            lastNightSleep = sleep;
            lastNightDate = logDate;
            lastNightDaysAgo = daysAgo;
          }

          // Baseline: de nachten van de afgelopen 14 dagen.
          if (daysAgo <= 14) {
            slaapPerDatum[logDate] = sleep;
          }
        } catch (e) {
          AppLogger.warning(
            'Ongeldig slaaplog overgeslagen bij baseline-check ($dateStr)',
            error: e,
          );
        }
      }

      if (lastNightDate == null) return null;

      // De baseline is het gemiddelde van de twee weken VÓÓR de laatste
      // nacht. De afwijkende nacht zelf telt niet mee: anders trekt hij
      // zijn eigen referentie omlaag en wordt de afwijking onderschat
      // ("5.3u, 40% minder" zou dan een stillere baseline opleveren dan
      // het werkelijke gemiddelde).
      final laatsteNacht = lastNightDate;
      final baselineStart = DateTime(
        laatsteNacht.year,
        laatsteNacht.month,
        laatsteNacht.day - 14,
      );
      final baselineEnd = DateTime(
        laatsteNacht.year,
        laatsteNacht.month,
        laatsteNacht.day - 1,
      );
      double totalSleep = 0;
      int sleepDays = 0;
      slaapPerDatum.forEach((datum, uren) {
        if (datum.isBefore(baselineStart) || datum.isAfter(baselineEnd)) return;
        totalSleep += uren;
        sleepDays++;
      });

      if (sleepDays < 5) return null;

      final baseline = totalSleep / sleepDays;
      final deviation = ((lastNightSleep - baseline) / baseline * 100).abs();
      final isDecrease = lastNightSleep < baseline;

      // Alert if sleep dropped >30% below baseline and below 6 hours
      if (isDecrease && lastNightSleep < 6 && deviation > 30) {
        return SleepAlert(
          type: 'slaap_afname',
          title: NotifStrings.sleepWarning,
          message: NotifStrings.sleepWarningBody(lastNightSleep, deviation.toStringAsFixed(0), baseline),
          severity: 'high',
        );
      }

      // Mild alert if sleep decreased >20%
      if (isDecrease && lastNightSleep < 7 && deviation > 20) {
        return SleepAlert(
          type: 'slaap_afname_mild',
          title: NotifStrings.lessSleep,
          message: NotifStrings.lessSleepBody(lastNightSleep, deviation.toStringAsFixed(0)),
          severity: 'medium',
        );
      }

      // Also check for hypersomnia (depression warning)
      if (!isDecrease && lastNightSleep > baseline * 1.5 && lastNightSleep > 10) {
        return SleepAlert(
          type: 'slaap_toename',
          title: NotifStrings.muchSleep,
          message: NotifStrings.muchSleepBody(lastNightSleep, baseline),
          severity: 'medium',
        );
      }

      return null;
    } catch (e) {
      return null;
    }
  }

  double _extractSleep(Map<String, dynamic> log) {
    final rawSleep = log['sleep_hours'];
    if (rawSleep != null) {
      if (rawSleep is num) return rawSleep.toDouble();
      if (rawSleep is String) return double.tryParse(rawSleep) ?? 0;
    }
    final rawUren = log['uren_slaap'];
    if (rawUren != null) {
      if (rawUren is num) return rawUren.toDouble();
      if (rawUren is String) return double.tryParse(rawUren) ?? 0;
    }
    return 0;
  }

  /// Check SRT score deviation — social rhythm disruption
  Future<SRTAlert?> checkSRTStability() async {
    try {
      final now = DateTime.now();
      double totalScore = 0;
      int daysWithData = 0;
      double last7Days = 0;
      int last7DaysWithData = 0;

      for (int i = 0; i < 14; i++) {
        final checkDate = now.subtract(Duration(days: i));
        final dateStr = '${checkDate.year}-${checkDate.month.toString().padLeft(2, '0')}-${checkDate.day.toString().padLeft(2, '0')}';
        final activities = await db.getSrmActivities(dateStr);

        double dayScore = 0;
        int dayCount = 0;
        for (var a in activities) {
          final pScore = a['p_score'];
          if (pScore != null) {
            final score = pScore is int ? pScore : int.tryParse('$pScore') ?? 0;
            dayScore += score;
            dayCount++;
          }
        }

        if (dayCount > 0) {
          final ps = dayScore / dayCount;
          if (i < 7) {
            last7Days += ps;
            last7DaysWithData++;
          }
          totalScore += ps;
          daysWithData++;
        }
      }

      // Minimaal 3 waarneemdagen in de laatste 7 dagen, anders is het signaal te dun.
      if (last7DaysWithData < 3 || daysWithData < 5) return null;

      final recentAvg = last7Days / last7DaysWithData;
      final baselineAvg = totalScore / daysWithData;

      if (baselineAvg > 0 && recentAvg < baselineAvg * 0.7) {
        return SRTAlert(
          type: 'srt_daling',
          title: '📉 Ritme verstoord',
          message: NotifStrings.srtDropped,
          severity: 'medium',
        );
      }

      return null;
    } catch (e) {
      return null;
    }
  }

  /// Check prodromal warning signs trend
  Future<ProdromalAlert?> checkProdromalTrend() async {
    try {
      final recent = await db.getRecentProdromalTrends(3);
      if (recent.length < 2) return null;

      int totalWarnings = 0;
      for (var day in recent) {
        totalWarnings += day['warning_count'] as int? ?? 0;
      }

      if (totalWarnings >= 8) {
        return ProdromalAlert(
          type: 'voortekenen_hoog',
          title: '⚠️ Veel voortekenen',
          message: NotifStrings.warningCount3Days(totalWarnings, true),
          severity: 'high',
        );
      }

      if (totalWarnings >= 5) {
        return ProdromalAlert(
          type: 'voortekenen_matig',
          title: '📋 Voortekenen aanwezig',
          message: NotifStrings.warningCount3Days(totalWarnings, false),
          severity: 'medium',
        );
      }

      return null;
    } catch (e) {
      return null;
    }
  }

  /// Run all checks and return actionable alerts
  Future<List<Alert>> runAllChecks() async {
    final alerts = <Alert>[];

    final sleepAlert = await checkSleepBaseline();
    if (sleepAlert != null) alerts.add(sleepAlert);

    final srtAlert = await checkSRTStability();
    if (srtAlert != null) alerts.add(srtAlert);

    final prodAlert = await checkProdromalTrend();
    if (prodAlert != null) alerts.add(prodAlert);

    return alerts;
  }
}

abstract class Alert {
  String get type;
  String get title;
  String get message;
  String get severity;
}

class SleepAlert implements Alert {
  @override
  final String type;
  @override
  final String title;
  @override
  final String message;
  @override
  final String severity;

  SleepAlert({required this.type, required this.title, required this.message, required this.severity});
}

class SRTAlert implements Alert {
  @override
  final String type;
  @override
  final String title;
  @override
  final String message;
  @override
  final String severity;

  SRTAlert({required this.type, required this.title, required this.message, required this.severity});
}

class ProdromalAlert implements Alert {
  @override
  final String type;
  @override
  final String title;
  @override
  final String message;
  @override
  final String severity;

  ProdromalAlert({required this.type, required this.title, required this.message, required this.severity});
}
