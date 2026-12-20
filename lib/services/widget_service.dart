import 'dart:developer' as developer;

import 'package:flutter/services.dart';

import '../service_locator.dart';
import 'notification_helper.dart';

/// Service that handles home screen widget interactions.
///
/// When user taps a mood button on the widget, the Android side
/// stores the mood value and notifies Flutter via MethodChannel.
/// This service picks up that value and saves it to the database.
class WidgetService {
  static const MethodChannel _channel =
      MethodChannel('com.ritme.ritme/widget');
  static bool _initialized = false;

  /// Initialize the widget service. Call this in main() before runApp().
  static Future<void> initialize() async {
    if (_initialized) return;

    _channel.setMethodCallHandler(_handleMethodCall);
    _initialized = true;

    // Check if there's a pending mood from a widget tap
    await _checkPendingMood();

    developer.log('WidgetService initialized', name: 'WidgetService');
  }

  static Future<dynamic> _handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'onMoodSelected':
        final mood = call.arguments['mood'] as double? ;
        if (mood != null) {
          await _saveMood(mood);
        }
        return null;
      case 'onMedicationLogged':
        final medId = call.arguments['medId'] as int?;
        if (medId != null) {
          await _logMedication(medId);
        }
        return null;
      default:
        throw MissingPluginException('Method ${call.method} not implemented');
    }
  }

  /// Check if there's a pending mood value from a widget tap
  /// that occurred while the app was closed.
  static Future<void> _checkPendingMood() async {
    try {
      final pendingMood = await _channel.invokeMethod('getPendingMood');
      if (pendingMood != null) {
        final mood = pendingMood is double
            ? pendingMood
            : double.tryParse(pendingMood.toString());
        if (mood != null) {
          await _saveMood(mood);
        }
      }
    } catch (e) {
      developer.log('No pending mood from widget', name: 'WidgetService');
    }
  }

  /// Log a medication intake from a widget tap.
  static Future<void> _logMedication(int medId) async {
    try {
      final now = DateTime.now();
      final today =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      // We use a simple 1-dose confirmation for widget taps.
      await db.insertMedicationIntakeMap({
        'medication_id': medId,
        'date': today,
        'aantal_ingenomen': 1,
      });

      // Ook een inname vanaf de widget telt als afgevinkt: herplan de
      // medicatie-herinneringen zodat de melding van vandaag niet blijft staan.
      try {
        await NotificationHelper.instance.rescheduleAllMedicationReminders();
      } catch (e) {
        developer.log(
          'Widget medication reminder reschedule failed: $e',
          name: 'WidgetService',
          error: e,
        );
      }

      developer.log('Widget medication logged: $medId', name: 'WidgetService');
    } catch (e, stackTrace) {
      developer.log('Failed to log widget medication',
          name: 'WidgetService', error: e, stackTrace: stackTrace);
    }
  }

  /// Save mood to daily_logs with default sleep hours.
  static Future<void> _saveMood(double mood) async {
    try {
      final now = DateTime.now();
      final today =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      // Merge-preserving: laad bestaande rij zodat slaap/overige velden
      // blijven staan (upsertDailyLog vervangt de hele rij)
      final existing = await db.getDailyLog(today);
      final log = existing != null ? Map<String, dynamic>.from(existing) : <String, dynamic>{};
      log['date'] = today;
      log['stemming_hoog'] = mood;
      log['stemming_laag'] = mood;
      log['gesplitste_stemming'] = 0;
      await db.upsertDailyLog(log);

      developer.log('Widget mood saved: $mood', name: 'WidgetService');
    } catch (e, stackTrace) {
      developer.log('Failed to save widget mood',
          name: 'WidgetService', error: e, stackTrace: stackTrace);
    }
  }
}
