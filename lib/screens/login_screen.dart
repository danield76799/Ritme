import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:permission_handler/permission_handler.dart';
import '../service_locator.dart';
import '../theme/app_theme.dart';
import '../utils/logger.dart';
import '../utils/pin_lockout.dart';
import 'dashboard_screen.dart';
import '../generated/l10n/app_localizations.dart';

class LoginScreen extends StatefulWidget {
  /// Wanneer `true` wordt dit scherm over een actieve sessie gelegd na
  /// inactiviteit; bij ontgrendelen wordt het scherm weer weggepopt zodat
  /// open invoervelden en schermen eronder behouden blijven.
  final bool unlockOnly;

  const LoginScreen({super.key, this.unlockOnly = false});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _pinController = TextEditingController();

  final LocalAuthentication _localAuth = LocalAuthentication();
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  
  bool _isFirstTime = false;
  String _errorMessage = '';
  bool _isLoading = true;
  bool _biometricAvailable = false;
  bool _biometricEnabled = false;
  Timer? _lockoutTimer;
  Duration _lockoutRemaining = Duration.zero;

  @override
  void initState() {
    super.initState();
    AppLockGuard.isLockScreenVisible = true;
    _checkSetup();
  }

  void _startLockoutTimer(Duration remaining) {
    _lockoutTimer?.cancel();
    if (remaining <= Duration.zero) {
      if (mounted) {
        setState(() {
          _lockoutRemaining = Duration.zero;
        });
      }
      return;
    }
    final endTime = DateTime.now().add(remaining);
    setState(() {
      _lockoutRemaining = remaining;
      _errorMessage = AppLocalizations.of(context)
          .pinTeVeelPogingen(remaining.inSeconds.clamp(1, 9999));
    });
    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final left = endTime.difference(DateTime.now());
      if (left <= Duration.zero) {
        timer.cancel();
        setState(() {
          _lockoutRemaining = Duration.zero;
          _errorMessage = '';
        });
      } else {
        setState(() {
          _lockoutRemaining = left;
          _errorMessage = AppLocalizations.of(context)
              .pinTeVeelPogingen(left.inSeconds.clamp(1, 9999));
        });
      }
    });
  }

  Future<void> _clearLockoutState() async {
    _lockoutTimer?.cancel();
    _lockoutRemaining = Duration.zero;
    try {
      final settings = await db.getSettings();
      if (settings != null &&
          (settings.containsKey(PinLockout.failedAttemptsKey) ||
              settings.containsKey(PinLockout.lockedUntilKey))) {
        final cleaned = Map<String, dynamic>.from(settings)
          ..remove(PinLockout.failedAttemptsKey)
          ..remove(PinLockout.lockedUntilKey);
        await db.updateSettingsMap(cleaned);
      }
    } catch (e, stack) {
      AppLogger.warning(
        'Lockout-status wissen mislukt',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> _completeUnlock() async {
    await _clearLockoutState();
    AppLockGuard.isUnlocked = true;
    AppLockGuard.isLockScreenVisible = false;
    if (!mounted) return;
    if (widget.unlockOnly && Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const DashboardScreen()),
      );
    }
  }

  Future<void> _checkSetup() async {
    try {
      final pinSet = await db.hasPinSet();
      final currentSettings = await db.getSettings();
      final existingLockout =
          PinLockout.remainingLockout(currentSettings, DateTime.now());
      
      // Check biometrie (alleen op mobile)
      if (!kIsWeb) {
        try {
          final canCheckBiometrics = await _localAuth.canCheckBiometrics;
          final isDeviceSupported = await _localAuth.isDeviceSupported();
          
          _biometricAvailable = canCheckBiometrics || isDeviceSupported;
          
          if (_biometricAvailable) {
            final biometricEnabled = await _secureStorage.read(key: 'biometric_enabled');
            _biometricEnabled = biometricEnabled == 'true';
            if (!_biometricEnabled) {
              // Fallback: controleer ook de database. De secure storage kan leeg
              // zijn na een herinstallatie terwijl de gebruiker biometrie eerder
              // wél had ingeschakeld.
              try {
                final settings = currentSettings ?? await db.getSettings();
                final stored = settings?['biometric_enabled']?.toString();
                _biometricEnabled = stored == '1' || stored == 'true';
                if (_biometricEnabled) {
                  // Herstel de secure storage zodat de app meteen kan inloggen.
                  await _secureStorage.write(key: 'biometric_enabled', value: 'true');
                }
              } catch (_) {
                // DB-lees is optioneel, fallback naar false.
              }
            }
          }
        } on PlatformException catch (e) {
          AppLogger.warning('Biometric check error', error: e);
        }
      }
      
      if (!mounted) return;
      setState(() {
        _isFirstTime = !pinSet;
        _isLoading = false;
      });
      if (existingLockout > Duration.zero) {
        _startLockoutTimer(existingLockout);
      }
      
      // Probeer biometrische login als beschikbaar (alleen als er al een PIN is ingesteld).
      // Wacht tot de eerste frame is gerenderd zodat de native prompt betrouwbaar opent.
      if (!kIsWeb && _biometricEnabled && _biometricAvailable && pinSet) {
        AppLogger.info('Triggering biometric login: enabled=$_biometricEnabled, available=$_biometricAvailable, pinSet=$pinSet');
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _authenticateWithBiometrics();
        });
      } else {
        AppLogger.info('Skipping biometric login: enabled=$_biometricEnabled, available=$_biometricAvailable, pinSet=$pinSet, kIsWeb=$kIsWeb');
      }
    } catch (e) {
      AppLogger.error('Failed to check setup', error: e);
      if (!mounted) return;
      setState(() {
        _errorMessage = AppLocalizations.of(context).konAppNietInitialiseren;
        _isLoading = false;
      });
    }
  }

  Future<bool> _authenticateWithBiometrics({bool navigateOnSuccess = true}) async {
    try {
      final bool didAuthenticate = await _localAuth.authenticate(
        localizedReason: AppLocalizations.of(context).authenticateerOmRitme,
        biometricOnly: false,
        sensitiveTransaction: false,
        persistAcrossBackgrounding: true,
      );

      if (didAuthenticate && mounted) {
        // Zorg dat er altijd een PIN bestaat voordat we verdergaan. Anders
        // zou biometrie de PIN volledig kunnen omzeilen.
        final pinSet = await db.hasPinSet();
        if (!mounted) return false;
        if (!pinSet) {
          setState(() => _isFirstTime = true);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppLocalizations.of(context).stelPin),
              backgroundColor: AppTheme.warning,
            ),
          );
          return false;
        }
        if (navigateOnSuccess) {
          await _completeUnlock();
        }
      } else if (!didAuthenticate && mounted) {
        // Biometrie geannuleerd of mislukt. Toon PIN-fallback bericht zodat
        // gebruiker weet dat hij via PIN kan inloggen. Alleen tonen als er
        // al een PIN bestaat (anders is dit een eerste-setup flow).
        final pinExists = await db.hasPinSet();
        if (!mounted) return didAuthenticate;
        if (pinExists) {
          setState(() {
            _errorMessage = AppLocalizations.of(context).biometrieGeannuleerdPinInvoeren;
          });
        }
      }
      return didAuthenticate;
    } on PlatformException catch (e, stackTrace) {
      AppLogger.error('Biometric auth error', error: e, stackTrace: stackTrace);
      if (mounted) {
        setState(() {
          _errorMessage = AppLocalizations.of(context).biometrieMisluktPinInvoeren;
        });
      }
      return false;
    }
  }

  Future<void> _login() async {
    setState(() {
      _errorMessage = '';
    });

    final pin = _pinController.text.trim();

    if (pin.isEmpty) {
      setState(() {
        _errorMessage = AppLocalizations.of(context).voerEenPinIn;
      });
      return;
    }

    try {
      if (_isFirstTime) {
        if (pin.length < 4) {
          setState(() {
            _errorMessage = AppLocalizations.of(context).pinMinimaal4Cijfers;
          });
          return;
        }
        await db.updatePin(pin);

        // Biometrie is verplicht (indien beschikbaar). Als biometrie niet
        // beschikbaar is, ga direct door naar notificaties.
        if (!kIsWeb && _biometricAvailable) {
          _showEnableBiometricDialog();
          return;
        }

        // Geen biometrie beschikbaar → PIN-only flow.
        _showNotificationDialog();
        return;
      }

      final now = DateTime.now();
      final settings = await db.getSettings();
      final remaining = PinLockout.remainingLockout(settings, now);
      if (remaining > Duration.zero) {
        if (mounted) _startLockoutTimer(remaining);
        return;
      }

      final isValid = await db.validateLoginPin(pin);
      if (isValid != null) {
        await _completeUnlock();
      } else {
        final failure = PinLockout.computeFailure(settings, now);
        final updated = Map<String, dynamic>.from(settings ?? {});
        updated[PinLockout.failedAttemptsKey] = failure.attempts;
        if (failure.lockedUntil != null) {
          updated[PinLockout.lockedUntilKey] =
              failure.lockedUntil!.toIso8601String();
        }
        await db.updateSettingsMap(updated);
        if (!mounted) return;
        if (failure.lockoutDuration > Duration.zero) {
          _startLockoutTimer(failure.lockoutDuration);
        } else {
          setState(() {
            _errorMessage = AppLocalizations.of(context).ongeldigePin;
          });
        }
      }
    } catch (e, stackTrace) {
      AppLogger.error('Login error', error: e, stackTrace: stackTrace);
      if (!mounted) return;
      setState(() {
        _errorMessage = AppLocalizations.of(context).inloggenMisluktProbeer;
      });
    }
  }

  void _showEnableBiometricManuallyDialog() async {
    // Biometrie mag alleen bovenop een bestaande PIN worden geactiveerd.
    final pinSet = await db.hasPinSet();
    if (!pinSet) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).stelEerstPin),
          backgroundColor: AppTheme.warning,
        ),
      );
      setState(() => _isFirstTime = true);
      return;
    }

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.fingerprint, color: Theme.of(dialogContext).colorScheme.primary),
            const SizedBox(width: 8),
            Text(AppLocalizations.of(dialogContext).biometrieActiveren),
          ],
        ),
        content: Text(
          AppLocalizations.of(dialogContext).biometrieInschakelenVraag,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(AppLocalizations.of(dialogContext).annuleren),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              final bool didAuthenticate =
                  await _authenticateWithBiometrics(navigateOnSuccess: false);
              if (didAuthenticate) {
                await _secureStorage.write(key: 'biometric_enabled', value: 'true');
                try {
                  await db.updateBiometricEnabled(true);
                } catch (e, stack) {
                  AppLogger.warning(
                    'Biometrie-vlag opslaan in database mislukt',
                    error: e,
                    stackTrace: stack,
                  );
                }
                if (mounted) {
                  setState(() => _biometricEnabled = true);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(AppLocalizations.of(context).biometrieGeactiveerd),
                      backgroundColor: AppTheme.success,
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Theme.of(dialogContext).colorScheme.primary),
            child: Text(
              AppLocalizations.of(dialogContext).activeren,
              style: TextStyle(color: Theme.of(dialogContext).colorScheme.onPrimary),
            ),
          ),
        ],
      ),
    );
  }

  void _showEnableBiometricDialog() {
    // Biometrie is verplicht (verplichte verificatie). Gebruiker kan alleen
    // via PIN verder als biometrie niet beschikbaar is.
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false, // Blokkeer back-button
        child: AlertDialog(
          title: Text(AppLocalizations.of(dialogContext).biometrieVerplichtTitel),
          content: Text(
            AppLocalizations.of(dialogContext).biometrieVerplichtInhoud,
          ),
          actions: [
            ElevatedButton(
              onPressed: () async {
                final bool didAuthenticate =
                    await _authenticateWithBiometrics(navigateOnSuccess: false);
                if (didAuthenticate) {
                  await _secureStorage.write(key: 'biometric_enabled', value: 'true');
                  // Bewaar de vlag ook in de database zodat herinstallatie hem niet kwijt is.
                  try {
                    await db.updateBiometricEnabled(true);
                  } catch (e, stack) {
                    AppLogger.warning(
                      'Biometrie-vlag opslaan in database mislukt',
                      error: e,
                      stackTrace: stack,
                    );
                  }
                  if (mounted && dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                    _showNotificationDialog();
                  }
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: Theme.of(dialogContext).colorScheme.primary),
              child: Text(AppLocalizations.of(dialogContext).biometrieVerplichtBevestigen,
                  style: TextStyle(color: Theme.of(dialogContext).colorScheme.onPrimary)),
            ),
          ],
        ),
      ),
    );
  }

  void _showNotificationDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(AppLocalizations.of(dialogContext).notificaties),
        content: Text(
          AppLocalizations.of(dialogContext).notificatiesOntvangenVraag,
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              _completeUnlock();
            },
            child: Text(AppLocalizations.of(dialogContext).neeBedankt),
          ),
          ElevatedButton(
            onPressed: () async {
              // Request notification permission
              await Permission.notification.request();
              if (mounted && dialogContext.mounted) {
                Navigator.pop(dialogContext);
                await _completeUnlock();
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Theme.of(dialogContext).colorScheme.primary),
            child: Text(AppLocalizations.of(dialogContext).jaInschakelen, style: TextStyle(color: Theme.of(dialogContext).colorScheme.onPrimary)),
          ),
        ],
      ),
    );
  }

  void _showForgotPinDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppTheme.warning),
            const SizedBox(width: 8),
            Text(AppLocalizations.of(context).pinVergeten),
          ],
        ),
        content: Text(
          AppLocalizations.of(context).pinVergetenInhoud,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).annuleren),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _showResetConfirmationDialog();
            },
            style: TextButton.styleFrom(foregroundColor: AppTheme.dangerOn(Theme.of(context).brightness)),
            child: Text(AppLocalizations.of(context).appResetten),
          ),
        ],
      ),
    );
  }

  void _showResetConfirmationDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context).laatsteWaarschuwing),
        content: Text(
          AppLocalizations.of(context).laatsteWaarschuwingInhoud,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).neeAnnuleren),
          ),
          ElevatedButton(
            onPressed: () async {
              await _resetApp();
            },
            style: ElevatedButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.errorContainer, foregroundColor: Theme.of(context).colorScheme.onErrorContainer),
            child: Text(AppLocalizations.of(context).jaResetAlles, style: TextStyle(color: Theme.of(context).colorScheme.onPrimary)),
          ),
        ],
      ),
    );
  }

  Future<void> _resetApp() async {
    try {
      await _secureStorage.delete(key: 'biometric_enabled');
      await _secureStorage.delete(key: 'password_hash');
      // Wis ook de database-vlag zodat een toekomstige herinstallatie de app
      // niet in een half-ingestelde staat achterlaat.
      try {
        await db.updateBiometricEnabled(false);
      } catch (e, stack) {
        AppLogger.warning(
          'Biometrie-vlag wissen in database mislukt',
          error: e,
          stackTrace: stack,
        );
      }
      await db.clearAllData();
      
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).appGeresetStartOpnieuw),
            backgroundColor: AppTheme.success,
          ),
        );
        _lockoutTimer?.cancel();
        setState(() {
          _isFirstTime = true;
          _lockoutRemaining = Duration.zero;
          _pinController.clear();
          _errorMessage = '';
        });
      }
    } catch (e, stackTrace) {
      AppLogger.error('App reset error', error: e, stackTrace: stackTrace);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).foutResetten(e)),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    AppLockGuard.isLockScreenVisible = false;
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLockedOut = _lockoutRemaining > Duration.zero;
    return PopScope(
      canPop: !widget.unlockOnly,
      child: Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: _isLoading
          ? Container(
              color: Theme.of(context).colorScheme.surface,
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.favorite, size: 64, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(height: 16),
                    Text(AppLocalizations.of(context).laden, style: TextStyle(fontSize: 18, color: Theme.of(context).colorScheme.primary)),
                  ],
                ),
              ),
            )
          : SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ClipOval(
                        child: Image.asset(
                          'assets/logo_hero.png',
                          width: 120,
                          height: 120,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(height: 32),
                      Text(
                        'Ritme',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _isFirstTime
                            ? AppLocalizations.of(context).stelPinOmTeBeginnen
                            : AppLocalizations.of(context).voerJePinIn,
                        style: TextStyle(
                          fontSize: 16,
                          color: Theme.of(context).textTheme.bodyMedium?.color,
                        ),
                      ),
                      const SizedBox(height: 32),
                      
                      // Biometrische login knop (alleen op mobile)
                      if (!kIsWeb && _biometricAvailable && _biometricEnabled && !_isFirstTime)
                        Column(
                          children: [
                            ElevatedButton.icon(
                              onPressed: _authenticateWithBiometrics,
                              icon: const Icon(Icons.lock_outline, size: 28),
                              label: Text(
                                AppLocalizations.of(context).loginMetBiometrie,
                                style: const TextStyle(fontSize: 16),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Theme.of(context).colorScheme.surface,
                                foregroundColor: Theme.of(context).colorScheme.primary,
                                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(AppTheme.smallRadius),
                                  side: BorderSide(color: Theme.of(context).colorScheme.primary),
                                ),
                              ),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              AppLocalizations.of(context).ofWord,
                              style: TextStyle(color: Theme.of(context).colorScheme.outline),
                            ),
                            const SizedBox(height: 24),
                          ],
                        ),

                      // Activeer biometrie (als beschikbaar, maar nog niet ingeschakeld)
                      if (!kIsWeb && _biometricAvailable && !_biometricEnabled && !_isFirstTime)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: TextButton.icon(
                            onPressed: () => _showEnableBiometricManuallyDialog(),
                            icon: Icon(Icons.fingerprint, color: Theme.of(context).colorScheme.primary),
                            label: Text(
                              AppLocalizations.of(context).biometrieActiveren,
                              style: TextStyle(color: Theme.of(context).colorScheme.primary),
                            ),
                          ),
                        ),
                      
                      Container(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: Column(
                          children: [
                            TextField(
                              controller: _pinController,
                              keyboardType: TextInputType.number,
                              obscureText: true,
                              maxLength: 6,
                              decoration: InputDecoration(
                                labelText: AppLocalizations.of(context).pin,
                                hintText: _isFirstTime
                                    ? AppLocalizations.of(context).minimaal4Cijfers
                                    : AppLocalizations.of(context).voerJePinIn,
                                prefixIcon: const Icon(Icons.pin),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(AppTheme.smallRadius),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(AppTheme.smallRadius),
                                  borderSide: BorderSide(
                                    color: Theme.of(context).colorScheme.primary,
                                    width: 2,
                                  ),
                                ),
                              ),
                              onSubmitted: (_) => _login(),
                            ),
                            const SizedBox(height: 16),
                            if (_errorMessage.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  // Gefixte light-tinten vielen uit elkaar
                                  // in dark mode: dangerOn kiest per mode.
                                  color: AppTheme.dangerOn(Theme.of(context).brightness).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(AppTheme.smallRadius),
                                  border: Border.all(color: AppTheme.dangerOn(Theme.of(context).brightness).withValues(alpha: 0.4)),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.error_outline,
                                        color: AppTheme.dangerOn(Theme.of(context).brightness), size: 20),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _errorMessage,
                                        style:
                                            TextStyle(color: AppTheme.dangerOn(Theme.of(context).brightness)),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: 24),
                            SizedBox(
                              width: double.infinity,
                              height: 50,
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Theme.of(context).colorScheme.primary,
                                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(AppTheme.smallRadius),
                                  ),
                                ),
                                onPressed: isLockedOut ? null : _login,
                                child: Text(
                                  _isFirstTime
                                      ? AppLocalizations.of(context).pinInstellen
                                      : AppLocalizations.of(context).inloggen,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                            
                            // PIN vergeten knop (alleen bij bestaande PIN)
                            if (!_isFirstTime)
                              Padding(
                                padding: const EdgeInsets.only(top: 16),
                                child: TextButton(
                                  onPressed: _showForgotPinDialog,
                                  child: Text(
                                    AppLocalizations.of(context).pinVergeten,
                                    style: TextStyle(
                                      color: Theme.of(context).textTheme.bodyMedium?.color,
                                      fontSize: 14,
                                    ),
                                  ),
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
      ),
    );
  }
}
