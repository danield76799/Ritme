part of 'notification_helper.dart';

abstract class _NotificationBase {
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  Future<void> _ensureTimeZoneInitialized();
  Future<void> cancelAllReminders();
  Future<void> showImmediateNotification({
    required String title,
    required String body,
    String? payload,
  });
  Future<int> rescheduleAllMedicationReminders();
  Future<void> cancelMedicationReminder(int id);
  Future<String?> rescheduleCheckinReminders();
  Future<void> rescheduleWeekDigest();
  Future<void> rescheduleBackupReminder();
  Future<int> rescheduleAppointmentReminders();
}
