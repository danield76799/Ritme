import 'package:flutter/material.dart';

import '../generated/l10n/app_localizations.dart';
import '../service_locator.dart';
import '../services/notification_helper.dart';
import '../theme/app_theme.dart';
import '../utils/logger.dart';

/// Korte avondvraag: "Hoe laat ga je vanavond slapen?"
///
/// De melding op de ingestelde bedtijdtijd (standaard 18:30) opent dit scherm.
/// Het antwoord wordt als `bed_time` van vandaag opgeslagen, zodat de ochtend
/// check-in van morgen de slaapduur kan berekenen ook als de volledige avond
/// check-in niet is ingevuld.
class BedtimeQuestionScreen extends StatefulWidget {
  const BedtimeQuestionScreen({super.key});

  @override
  State<BedtimeQuestionScreen> createState() => _BedtimeQuestionScreenState();
}

class _BedtimeQuestionScreenState extends State<BedtimeQuestionScreen> {
  TimeOfDay? _time;
  bool _loading = true;
  bool _saving = false;

  String get _todayKey {
    final d = DateTime.now();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  static TimeOfDay? _parseTime(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final parts = raw.split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return null;
    }
    return TimeOfDay(hour: h, minute: m);
  }

  static String _formatTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var fallback = const TimeOfDay(hour: 23, minute: 0);
    try {
      await ensureInitialized();
      final log = await db.getDailyLog(_todayKey);
      final settings = await db.getSettings();
      fallback = _parseTime(log?['bed_time']?.toString()) ??
          _parseTime(settings?['target_slapen']?.toString()) ??
          fallback;
    } catch (e) {
      AppLogger.error('Bedtijdvraag: laden mislukt', error: e);
    }
    if (!mounted) return;
    setState(() {
      _time = fallback;
      _loading = false;
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time ?? const TimeOfDay(hour: 23, minute: 0),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    if (picked != null && mounted) {
      setState(() => _time = picked);
    }
  }

  Future<void> _save() async {
    final time = _time;
    if (time == null || _saving) return;
    setState(() => _saving = true);
    try {
      await ensureInitialized();
      final today = _todayKey;
      final existing = await db.getDailyLog(today);
      final log = existing != null
          ? Map<String, dynamic>.from(existing)
          : <String, dynamic>{};
      log['date'] = today;
      log['bed_time'] = _formatTime(time);
      await db.upsertDailyLog(log);

      // Zodra de bedtijd bekend is, hoeft de vraag vandaag niet meer te komen.
      try {
        await NotificationHelper.instance.rescheduleCheckinReminders();
      } catch (e) {
        AppLogger.error('Bedtijdvraag: herplannen mislukt', error: e);
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).bedtijdOpgeslagen(_formatTime(time)),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      AppLogger.error('Bedtijdvraag: opslaan mislukt', error: e);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context).bedtijdOpslaanMislukt,
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.bedtijdVraag),
        foregroundColor: theme.colorScheme.onSurface,
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Padding(
                padding: const EdgeInsets.all(AppTheme.screenPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          child: Container(
                            padding: const EdgeInsets.all(24),
                            decoration: AppTheme.cardDecoration(context),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.bedtime_rounded,
                                  size: 48,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  l10n.bedtijdVraagTitel,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  l10n.bedtijdVraagSubtitel,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: AppTheme.mutedTextOn(
                                      theme.brightness,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 22),
                                OutlinedButton.icon(
                                  onPressed: _pickTime,
                                  icon: const Icon(Icons.schedule),
                                  label: Text(
                                    _time == null
                                        ? l10n.tikOmTijdInTeStellen
                                        : _formatTime(_time!),
                                    style: const TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 28,
                                      vertical: 16,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                TextButton(
                                  onPressed: _pickTime,
                                  child: Text(l10n.bedtijdAanpassen),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _saving ? null : _save,
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        backgroundColor: theme.colorScheme.primary,
                        foregroundColor: theme.colorScheme.onPrimary,
                      ),
                      child: _saving
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: theme.colorScheme.onPrimary,
                              ),
                            )
                          : Text(l10n.bedtijdOpslaan),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
