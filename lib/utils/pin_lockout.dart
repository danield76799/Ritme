/// Rate-limiting / tijdelijke blokkade na herhaalde foute PIN-pogingen
/// en hervergrendelingsbeleid bij inactiviteit.
class PinLockout {
  static const String failedAttemptsKey = 'pin_failed_attempts';
  static const String lockedUntilKey = 'pin_locked_until';

  /// Aantal foute pogingen zonder wachttijd; vanaf de 5e poging geldt een
  /// oplopende pauze.
  static const int maxFreeAttempts = 4;

  /// Bepaalt de blokkadeduur voor het totale aantal opeenvolgende fouten.
  static Duration lockoutDurationForAttempts(int attempts) {
    if (attempts <= maxFreeAttempts) return Duration.zero;
    return switch (attempts) {
      5 => const Duration(seconds: 30),
      6 => const Duration(minutes: 2),
      7 => const Duration(minutes: 5),
      _ => const Duration(minutes: 15),
    };
  }

  /// Leest het aantal eerdere mislukte pogingen uit de settings-map.
  static int readAttempts(Map<String, dynamic>? settings) {
    final raw = settings?[failedAttemptsKey];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse(raw?.toString() ?? '') ?? 0;
  }

  /// Resterende blokkadetijd op [now] (`Duration.zero` als niet geblokkeerd).
  static Duration remainingLockout(
    Map<String, dynamic>? settings,
    DateTime now,
  ) {
    final raw = settings?[lockedUntilKey]?.toString();
    if (raw == null || raw.isEmpty) return Duration.zero;
    final until = DateTime.tryParse(raw);
    if (until == null) return Duration.zero;
    final diff = until.difference(now);
    return diff.isNegative ? Duration.zero : diff;
  }

  /// Verwerkt één mislukte PIN-poging en geeft de nieuwe settings-velden +
  /// eventuele wachttijd terug.
  static ({int attempts, DateTime? lockedUntil, Duration lockoutDuration})
      computeFailure(Map<String, dynamic>? settings, DateTime now) {
    final attempts = readAttempts(settings) + 1;
    final duration = lockoutDurationForAttempts(attempts);
    final lockedUntil = duration > Duration.zero ? now.add(duration) : null;
    return (
      attempts: attempts,
      lockedUntil: lockedUntil,
      lockoutDuration: duration,
    );
  }
}

/// Beheert of de sessie op dit moment ontgrendeld is en of terugkeer uit de
/// achtergrond opnieuw om PIN/biometrie moet vragen.
class AppLockGuard {
  /// Na 5 minuten op de achtergrond vergrendelt de app automatisch opnieuw.
  /// Kortere onderbrekingen (biometrie-prompt, bestandskiezer, meldingen)
  /// onderbreken de sessie dus niet.
  static const Duration inactivityTimeout = Duration(minutes: 5);

  static bool isUnlocked = false;
  static bool isLockScreenVisible = false;

  /// Zet de vergrendelingsstatus terug naar de beginstand (o.a. voor tests).
  static void reset() {
    isUnlocked = false;
    isLockScreenVisible = false;
  }

  /// Pure beslislogica: moet de app bij `resumed` opnieuw vergrendelen?
  static bool shouldLockOnResume({
    required DateTime? pausedAt,
    required DateTime now,
    required bool unlocked,
    required bool lockScreenVisible,
    Duration timeout = inactivityTimeout,
  }) {
    if (!unlocked || lockScreenVisible || pausedAt == null) return false;
    return now.difference(pausedAt) >= timeout;
  }
}
