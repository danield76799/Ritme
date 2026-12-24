import 'package:flutter/material.dart';
import 'dart:async';
// import 'package:path/path.dart' as p;
import '../theme/app_theme.dart';
import '../service_locator.dart';
import '../utils/backup_crypto.dart';
import '../utils/logger.dart';
import '../services/backup_service.dart';
import '../services/backup_map_service.dart';
import '../services/notification_helper.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../main.dart';
import '../generated/l10n/app_localizations.dart';

class _CustomTimePickerDialog extends StatefulWidget {
  final TimeOfDay initialTime;
  final String label;

  const _CustomTimePickerDialog({
    required this.initialTime,
    required this.label,
  });

  @override
  State<_CustomTimePickerDialog> createState() => _CustomTimePickerDialogState();
}

class _CustomTimePickerDialogState extends State<_CustomTimePickerDialog> {
  late int selectedHour;
  late int selectedMinute;

  @override
  void initState() {
    super.initState();
    selectedHour = widget.initialTime.hour;
    selectedMinute = widget.initialTime.minute;
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Container(
        width: 300,
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.label,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).textTheme.bodyMedium?.color,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Hour picker
                _buildNumberPicker(
                  value: selectedHour,
                  min: 0,
                  max: 23,
                  onChanged: (value) => setState(() => selectedHour = value),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    ':',
                    style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.onSurface),
                  ),
                ),
                // Minute picker — stappen van 10 minuten (verzoek: geen
                // minuten-scrollen meer). Let op: tijden als 06:15 zijn dan
                // niet meer direct te kiezen; 06:10/06:20 wel.
                _buildNumberPicker(
                  value: selectedMinute,
                  min: 0,
                  max: 59,
                  step: 10,
                  onChanged: (value) => setState(() => selectedMinute = value),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    AppLocalizations.of(context).annuleer,
                    style: const TextStyle(color: Colors.grey, fontSize: 16),
                  ),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(
                      context,
                      TimeOfDay(hour: selectedHour, minute: selectedMinute),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  ),
                  child: Text(
                    AppLocalizations.of(context).klaar,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNumberPicker({
    required int value,
    required int min,
    required int max,
    int step = 1,
    required ValueChanged<int> onChanged,
  }) {
    return Container(
      width: 80,
      height: 180,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppTheme.smallRadius),
      ),
      child: ListWheelScrollView.useDelegate(
        itemExtent: 50,
        diameterRatio: 1.2,
        magnification: 1.2,
        useMagnifier: true,
        onSelectedItemChanged: (index) {
          onChanged(min + (index * step));
        },
        controller: FixedExtentScrollController(
          initialItem: (value - min) ~/ step,
        ),
        childDelegate: ListWheelChildBuilderDelegate(
          builder: (context, index) {
            final itemValue = min + (index * step);
            if (itemValue > max) return null;
            final isSelected = itemValue == value;
            return Container(
              alignment: Alignment.center,
              child: Text(
                itemValue.toString().padLeft(2, '0'),
                style: TextStyle(
                  fontSize: isSelected ? 28 : 20,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? Theme.of(context).colorScheme.primary : AppTheme.mutedText(context),
                ),
              ),
            );
          },
          childCount: ((max - min) ~/ step) + 1,
        ),
      ),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Map<String, dynamic>? _settings;
  bool _isLoading = true;
  String? _errorMessage;
  ThemeMode _themeMode = ThemeMode.system;

  // Controllers for text fields
  final _usernameController = TextEditingController();

  // Debounce voor het direct wegschrijven van de gebruikersnaam tijdens typen.
  Timer? _usernameSaveTimer;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _usernameSaveTimer?.cancel();
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final settings = await db.getSettings();
      if (!mounted) return;
      final appState = RitmeApp.of(context);
      setState(() {
        _settings = settings;
        _isLoading = false;
        // Sync huidige thema-modus van de app
        if (appState != null) _themeMode = appState.themeMode;
        // Update controllers with loaded values
        _usernameController.text = settings?['username']?.toString() ?? '';
      });
    } catch (e, stackTrace) {
      AppLogger.error('Failed to load settings', error: e, stackTrace: stackTrace);
      setState(() {
        _errorMessage = AppLocalizations.of(context).konInstellingenNietLaden;
        _isLoading = false;
      });
    }
  }

  /// Schrijft één instelling direct weg, zonder op een Opslaan-knop te wachten.
  ///
  /// Naam, slaapschema en dagelijkse doelen gebruiken dit; check-in
  /// herinneringen doen hetzelfde via _setCheckinSetting. Eén model voor het
  /// hele scherm: alles is meteen bewaard, er valt niets te vergeten.
  Future<void> _directOpslaan(String key, Object value) async {
    try {
      final existing = await db.getSettings();
      final merged = Map<String, dynamic>.from(existing ?? {});
      merged[key] = value;
      await db.updateSettingsMap(merged);
      if (mounted) setState(() => _settings = merged);
    } catch (e, stackTrace) {
      AppLogger.error('Instelling direct opslaan mislukt', error: e, stackTrace: stackTrace);
      if (mounted) _showError(AppLocalizations.of(context).konInstellingenNietOpslaan);
    }
  }

  /// Gebruikersnaam tijdens typen bewaren (met debounce); bij Enter of
  /// wegklikken meteen. Stil bij succes — de tekst blijft immers staan.
  void _usernameGewijzigd(String value) {
    _usernameSaveTimer?.cancel();
    _usernameSaveTimer = Timer(const Duration(milliseconds: 800), () {
      _directOpslaan('username', value);
    });
  }

  void _usernameNuOpslaan() {
    _usernameSaveTimer?.cancel();
    _directOpslaan('username', _usernameController.text);
  }

  void _showSuccess(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message, style: TextStyle(color: Theme.of(context).colorScheme.surface, fontWeight: FontWeight.w600)),
          backgroundColor: Colors.green[700],
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message, style: TextStyle(color: Theme.of(context).colorScheme.surface, fontWeight: FontWeight.w600)),
          backgroundColor: Colors.red[700],
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  Future<void> _showTimePicker(String label, String key,
      {Future<void> Function(String tijd)? onSaved}) async {
    // Parse current time or use default
    TimeOfDay currentTime;
    if (_settings?[key] != null) {
      final parts = _settings![key].toString().split(':');
      if (parts.length >= 2) {
        currentTime = TimeOfDay(
          hour: int.tryParse(parts[0]) ?? 8,
          minute: int.tryParse(parts[1]) ?? 0,
        );
      } else {
        currentTime = const TimeOfDay(hour: 8, minute: 0);
      }
    } else {
      currentTime = const TimeOfDay(hour: 8, minute: 0);
    }

    final TimeOfDay? picked = await showDialog<TimeOfDay>(
      context: context,
      builder: (BuildContext context) {
        return _CustomTimePickerDialog(
          initialTime: currentTime,
          label: label,
        );
      },
    );

    if (picked != null) {
      final timeString = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      setState(() {
        _settings ??= {};
        _settings![key] = timeString;
      });
      // Check-in tijden worden direct weggeschreven én gepland; de
      // slaapschema-tijden gaan pas bij "Opslaan" naar de DB en hebben geen
      // callback. De waarde gaat mee zodat de aanroeper hem kan persisteren —
      // anders leest de planner de oude tijd terug uit de DB.
      if (onSaved != null) await onSaved(timeString);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor, // Volgt thema (ook dark mode)
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).instellingen, style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
        elevation: 0,
        iconTheme: IconThemeData(color: Theme.of(context).colorScheme.onSurface),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary))
          : _errorMessage != null
              ? _buildErrorWidget()
              : _buildSettingsForm(),
    );
  }

  Widget _buildErrorWidget() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 48, color: AppTheme.danger(context)),
          const SizedBox(height: 12),
          Text(
            _errorMessage!,
            style: TextStyle(fontSize: 16, color: Theme.of(context).colorScheme.onSurface),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _loadData,
            child: Text(AppLocalizations.of(context).opnieuwProberen),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Eén opslagmodel voor het hele scherm: alles wordt direct
          // bewaard, er is geen Opslaan-knop meer.
          Text(
            AppLocalizations.of(context).wijzigingenDirectOpgeslagen,
            style: TextStyle(fontSize: 13, color: Theme.of(context).textTheme.bodySmall?.color),
          ),
          const SizedBox(height: 12),
          _buildSectionHeader(AppLocalizations.of(context).profiel),
          _buildTextField(
            AppLocalizations.of(context).gebruikersnaam,
            _usernameController,
            onChanged: _usernameGewijzigd,
            onEditingAfgerond: _usernameNuOpslaan,
          ),
          const SizedBox(height: 24),
          _buildSectionHeader(AppLocalizations.of(context).slaapschema),
          _buildTimeField(AppLocalizations.of(context).opstaan, 'target_opstaan',
              onSaved: (t) => _directOpslaan('target_opstaan', t)),
          _buildTimeField(AppLocalizations.of(context).slapen, 'target_slapen',
              onSaved: (t) => _directOpslaan('target_slapen', t)),
          const SizedBox(height: 24),
          _buildSectionHeader(AppLocalizations.of(context).dagelijkseDoelen),
          _buildTimeField(AppLocalizations.of(context).eersteContact, 'target_contact',
              onSaved: (t) => _directOpslaan('target_contact', t)),
          _buildTimeField(AppLocalizations.of(context).werkHobby, 'target_werk',
              onSaved: (t) => _directOpslaan('target_werk', t)),
          _buildTimeField(AppLocalizations.of(context).avondeten, 'target_eten',
              onSaved: (t) => _directOpslaan('target_eten', t)),
          const SizedBox(height: 24),
          _buildSectionHeader(AppLocalizations.of(context).weergave),
          _buildThemeSelector(),
          const SizedBox(height: 24),
          _buildSectionHeader(AppLocalizations.of(context).notificaties),
          _buildCheckinReminders(),
          const SizedBox(height: 12),
          // Eén testknop: laat zien hoe de check-in melding er echt uitziet,
          // inclusief de 'gisteren nog niet ingevuld'-regel als die geldt.
          _buildActionButton(
            AppLocalizations.of(context).testMeldingVersturen,
            () async {
              try {
                await NotificationHelper.instance.showCheckinPreview();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text(AppLocalizations.of(context).testNotificatieVerstuurd),
                        backgroundColor: AppTheme.success),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(AppLocalizations.of(context).fout(e)), backgroundColor: AppTheme.error),
                  );
                }
              }
            },
          ),
          _buildSectionHeader(AppLocalizations.of(context).medicatie),
          _buildActionButton(
                        AppLocalizations.of(context).medicatieBeheren,
            () => Navigator.pushNamed(context, '/medication'),
          ),
          const SizedBox(height: 8),
          _buildSectionHeader(AppLocalizations.of(context).backupHerstel),
          _buildBackupButtons(),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildBackupButtons() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildAutoBackupKeuze(),
        const SizedBox(height: 12),
        _buildActionButton(
                    AppLocalizations.of(context).backupMaken,
          () async {
            final gekozenWachtwoord = await _vraagOptioneelBackupWachtwoord();
            if (gekozenWachtwoord == null || !mounted) return;
            try {
              final backupPath = await BackupService.saveLocalBackup(
                password: gekozenWachtwoord.isEmpty ? null : gekozenWachtwoord,
              );
              // Backup is nu vers: schuif de herinnering op.
              // ignore: unawaited_futures
              NotificationHelper.instance.rescheduleBackupReminder();
              
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(AppLocalizations.of(context).backupOpgeslagen(backupPath)),
                    backgroundColor: Colors.green[700],
                    behavior: SnackBarBehavior.floating,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
                    duration: const Duration(seconds: 3),
                  ),
                );
              }
            } catch (e) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(AppLocalizations.of(context).backupError(e)),
                    backgroundColor: Colors.red[700],
                    behavior: SnackBarBehavior.floating,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
                    duration: const Duration(seconds: 3),
                  ),
                );
              }
            }
          },
        ),
        const SizedBox(height: 12),
        _buildActionButton(
                    AppLocalizations.of(context).backupHerstellen,
          _herstellenBackup,
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(AppTheme.smallRadius),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          child: SwitchListTile(
            value: _settingBool(NotificationHelper.backupReminderAanKey),
            onChanged: (v) => _setBackupHerinnering(v),
            secondary: Icon(Icons.backup_outlined,
                color: Theme.of(context).colorScheme.primary),
            title: Text(AppLocalizations.of(context).backupHerinneringTitel,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            subtitle: Text(AppLocalizations.of(context).backupHerinneringSubtitel,
                style: const TextStyle(fontSize: 12)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          ),
        ),
        const SizedBox(height: 8),
        _buildActionButton(
          AppLocalizations.of(context).logboekDelen,
          _deelLogboek,
        ),
      ],
    );
  }

  /// Vraagt optioneel een wachtwoord om de handmatige back-up te versleutelen.
  /// Geeft `null` terug bij annuleren, `''` voor een gewone (onversleutelde)
  /// back-up, of het gekozen wachtwoord.
  Future<String?> _vraagOptioneelBackupWachtwoord() async {
    final l10n = AppLocalizations.of(context);
    final pwController = TextEditingController();
    final confirmController = TextEditingController();
    String? foutmelding;
    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text(l10n.backupWachtwoordTitel),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.backupWachtwoordUitleg),
                  const SizedBox(height: 16),
                  TextField(
                    controller: pwController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: l10n.backupWachtwoordLabel,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) {
                      if (foutmelding != null) {
                        setDialogState(() => foutmelding = null);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: confirmController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: l10n.backupWachtwoordHerhaalLabel,
                      border: const OutlineInputBorder(),
                      errorText: foutmelding,
                    ),
                    onChanged: (_) {
                      if (foutmelding != null) {
                        setDialogState(() => foutmelding = null);
                      }
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(null),
                child: Text(l10n.annuleren),
              ),
              FilledButton(
                onPressed: () {
                  final pw = pwController.text;
                  final confirm = confirmController.text;
                  if (pw.isNotEmpty && pw != confirm) {
                    setDialogState(
                      () => foutmelding = l10n.backupWachtwoordMismatch,
                    );
                    return;
                  }
                  Navigator.of(dialogContext).pop(pw);
                },
                child: Text(l10n.backupMaken),
              ),
            ],
          ),
        ),
      );
    } finally {
      pwController.dispose();
      confirmController.dispose();
    }
  }

  /// Vraagt het wachtwoord van een versleuteld backupbestand.
  /// Geeft `null` terug bij annuleren.
  Future<String?> _vraagBackupWachtwoordVoorHerstel({
    String? foutmelding,
  }) async {
    final l10n = AppLocalizations.of(context);
    final pwController = TextEditingController();
    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(l10n.backupWachtwoordInvoerenTitel),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.backupWachtwoordInvoerenUitleg),
              const SizedBox(height: 16),
              TextField(
                controller: pwController,
                obscureText: true,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: l10n.backupWachtwoordLabel,
                  border: const OutlineInputBorder(),
                  errorText: foutmelding,
                ),
                onSubmitted: (value) {
                  if (value.isNotEmpty) {
                    Navigator.of(dialogContext).pop(value);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(null),
              child: Text(l10n.annuleren),
            ),
            FilledButton(
              onPressed: () {
                final pw = pwController.text;
                if (pw.isEmpty) return;
                Navigator.of(dialogContext).pop(pw);
              },
              child: Text(l10n.backupOntgrendelen),
            ),
          ],
        ),
      );
    } finally {
      pwController.dispose();
    }
  }

  /// Schakelt de tweewekelijkse backup-herinnering aan/uit.
  Future<void> _setBackupHerinnering(bool aan) async {
    try {
      final existing = await db.getSettings();
      final merged = Map<String, dynamic>.from(existing ?? {});
      merged[NotificationHelper.backupReminderAanKey] = aan ? '1' : '0';
      await db.updateSettingsMap(merged);
      if (mounted) setState(() => _settings = merged);
      await NotificationHelper.instance.rescheduleBackupReminder();
    } catch (e, stackTrace) {
      AppLogger.error('Backup-herinnering instelling opslaan mislukt',
          error: e, stackTrace: stackTrace);
      if (mounted) _showError(AppLocalizations.of(context).konInstellingenNietOpslaan);
    }
  }

  /// Deelt het technische logboek (laatste regels) via het deelvenster.
  Future<void> _deelLogboek() async {
    try {
      String versie = 'Ritme';
      try {
        final info = await PackageInfo.fromPlatform();
        versie = 'Ritme ${info.version}+${info.buildNumber}';
      } catch (e) {
        AppLogger.warning('App-versie ophalen voor logboek mislukt', error: e);
      }
      final log = await AppLogger.leesLog();
      await SharePlus.instance.share(
        ShareParams(text: '$versie — logboek\n\n$log', subject: 'Ritme logboek'),
      );
    } catch (e, stackTrace) {
      AppLogger.error('Logboek delen mislukt', error: e, stackTrace: stackTrace);
      if (mounted) _showError(AppLocalizations.of(context).konInstellingenNietOpslaan);
    }
  }

  /// Kiest een backupbestand, valideert het en toont eerst een preview vóór
  /// er echt hersteld wordt. Zo voorkom je per ongeluk importeren van een
  /// beschadigd of verkeerd bestand.
  Future<void> _herstellenBackup() async {
    if (!mounted) return;
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (result.isEmpty) return;
    final filePath = result.first.path;
    if (filePath == null) return;

    String? wachtwoord;
    Map<String, dynamic>? summary;
    final isEncrypted = await BackupService.isBackupFileEncrypted(filePath);
    if (isEncrypted) {
      String? foutmelding;
      while (mounted) {
        wachtwoord = await _vraagBackupWachtwoordVoorHerstel(
          foutmelding: foutmelding,
        );
        if (wachtwoord == null || !mounted) return;
        try {
          summary = await BackupService.inspectBackupFile(
            filePath,
            password: wachtwoord,
          );
          break;
        } on BackupWrongPasswordException {
          if (!mounted) return;
          foutmelding = AppLocalizations.of(context).backupWachtwoordOnjuist;
        } catch (e, stack) {
          AppLogger.warning('Versleutelde backup inspecteren mislukt',
              error: e, stackTrace: stack);
          if (mounted) _showError(AppLocalizations.of(context).backupOngeldig);
          return;
        }
      }
    } else {
      try {
        summary = await BackupService.inspectBackupFile(filePath);
      } catch (e, stack) {
        AppLogger.warning('Backup inspecteren mislukt',
            error: e, stackTrace: stack);
        if (mounted) _showError(AppLocalizations.of(context).backupOngeldig);
        return;
      }
    }

    if (summary == null || !mounted) return;
    final bevestig = await _toonBackupVoorbeeld(summary);
    if (bevestig != true || !mounted) return;

    try {
      final failures = await BackupService.restoreFromFile(
        filePath,
        password: wachtwoord,
      );
      if (mounted) {
        if (failures.isEmpty) {
          _showSuccess(AppLocalizations.of(context).backupSuccesvolHersteld);
        } else {
          _showError(AppLocalizations.of(context).backupDeelsMislukt(failures.join(', ')));
        }
        _loadData();
      }
    } catch (e, stack) {
      AppLogger.error('Backup herstellen mislukt', error: e, stackTrace: stack);
      if (mounted) _showError(AppLocalizations.of(context).herstelError(e));
    }
  }

  /// Toont een samenvatting van wat er in de backup zit en vraagt om
  /// bevestiging vóór het daadwerkelijke herstel.
  Future<bool?> _toonBackupVoorbeeld(Map<String, dynamic> summary) {
    final l10n = AppLocalizations.of(context);
    int n(String key) => (summary[key] as num?)?.toInt() ?? 0;
    final exportDatum = summary['export_date']?.toString();
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.backupVoorbeeldTitel),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (exportDatum != null && exportDatum.isNotEmpty)
              Text(l10n.backupExportDatum(exportDatum)),
            const SizedBox(height: 12),
            Text(
              l10n.backupBevat,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(l10n.backupDaglogs(n('daily_logs'))),
            Text(l10n.backupAfspraken(n('appointments'))),
            Text(l10n.backupMedicatie(n('medication_config'))),
            Text(l10n.backupDagboek(n('dagboek'))),
            Text(l10n.backupGewicht(n('weight_logs'))),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.annuleren),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.backupHerstellen),
          ),
        ],
      ),
    );
  }

  /// Keuze voor de automatische backup: Uit / Elke dag / Elke 3 dagen /
  /// Elke week. Wordt direct weggeschreven; de backup zelf draait bij de
  /// volgende opstart als het interval verstreken is. Daaronder staat
  /// wanneer de laatste automatische backup gemaakt is.
  ///
  /// Bovenaan: de backupmap (SAF). Zonder gekozen map belandt de backup in
  /// de app-map en is hij weg bij verwijderen — vandaar de waarschuwing.
  Widget _buildAutoBackupKeuze() {
    final l10n = AppLocalizations.of(context);
    final mapNaam = _settings?[BackupMapService.mapNaamKey]?.toString();
    final mapUri = _settings?[BackupMapService.mapUriKey]?.toString();
    // Naam leeg maar uri wel bewaard (sommige kiezer-teruggaven): toon de
    // uri-staart in plaats van "Niet gekozen".
    final mapWeergave = (mapNaam == null || mapNaam.isEmpty)
        ? ((mapUri == null || mapUri.isEmpty)
            ? null
            : '…${mapUri.substring(mapUri.length > 40 ? mapUri.length - 40 : 0)}')
        : mapNaam;
    final geenMap = mapWeergave == null;
    final freq = _settings?[BackupService.autoBackupFreqKey]?.toString() ?? BackupService.freqStandaard;
    final laatste = _settings?[BackupService.lastAutoBackupKey]?.toString();
    String label(String v) {
      if (v == BackupService.freqDagelijks) return l10n.freqDagelijks;
      if (v == BackupService.freq3Dagen) return l10n.freq3Dagen;
      if (v == BackupService.freqWeek) return l10n.freqWeek;
      return l10n.freqUit;
    }

    String laatsteTekst() {
      if (laatste == null || laatste.isEmpty) return l10n.autoBackupNooit;
      final dt = DateTime.tryParse(laatste);
      if (dt == null) return l10n.autoBackupNooit;
      final datum = '${dt.day}-${dt.month}-${dt.year}';
      return l10n.laatsteAutoBackup(datum);
    }

    const opties = [
      BackupService.freqUit,
      BackupService.freqDagelijks,
      BackupService.freq3Dagen,
      BackupService.freqWeek,
    ];

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.smallRadius),
        border: Border.all(color: Theme.of(context).colorScheme.outline),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.backupMapTitel,
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 14),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      geenMap ? l10n.geenMap : mapWeergave,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: geenMap
                            ? AppTheme.warning
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    if (geenMap)
                      Text(
                        l10n.geenMapUitleg,
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
                      ),
                    Text(
                      l10n.mapKiesTip,
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13, fontStyle: FontStyle.italic),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: _kiesBackupMap,
                child: Text(l10n.kiesMap),
              ),
            ],
          ),
          const Divider(height: 24),
          Text(
            l10n.backupFrequentie,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 14),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: opties
                .map((v) => ChoiceChip(
                      label: Text(label(v)),
                      selected: freq == v,
                      onSelected: (_) => _setBackupFreq(v),
                    ))
                .toList(),
          ),
          const SizedBox(height: 8),
          Text(
            laatsteTekst(),
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () async {
              if (!mounted) return;
              try {
                final made = await BackupService.maybeAutoBackup(force: true);
                if (!mounted) return;
                if (made) {
                  _showSuccess(AppLocalizations.of(context).backupTestGelukt);
                } else {
                  _showError(AppLocalizations.of(context).backupTestNietGemaakt);
                }
              } catch (e) {
                if (!mounted) return;
                _showError(AppLocalizations.of(context).backupTestFout(e));
              }
              if (mounted) _loadData();
            },
            child: Text(AppLocalizations.of(context).testAutomatischeBackup),
          ),
        ],
      ),
    );
  }

  /// Schrijft de backupfrequentie direct weg (zelfde patroon als de
  /// check-in-instellingen: geen Opslaan-knop nodig).
  Future<void> _setBackupFreq(String freq) async {
    try {
      final existing = await db.getSettings();
      final merged = Map<String, dynamic>.from(existing ?? {});
      merged[BackupService.autoBackupFreqKey] = freq;
      await db.updateSettingsMap(merged);
      if (mounted) setState(() => _settings = merged);
    } catch (e, stackTrace) {
      AppLogger.error('Backupfrequentie opslaan mislukt', error: e, stackTrace: stackTrace);
      if (mounted) _showError(AppLocalizations.of(context).konInstellingenNietOpslaan);
    }
  }

  /// Opent de systeemkiezer voor de backupmap (SAF) en herlaadt daarna de
  /// instellingen, zodat de gekozen mapnaam meteen in beeld staat. Bij
  /// falen een rode balk met de echte fout (nooit meer stil).
  Future<void> _kiesBackupMap() async {
    try {
      final uitslag = await BackupMapService.kiesBackupMap();
      if (uitslag.fout != null) {
        if (mounted) {
          _showError(AppLocalizations.of(context).fout(uitslag.fout!));
        }
        return;
      }
      final vers = await db.getSettings();
      if (mounted) setState(() => _settings = vers);
    } catch (e, stackTrace) {
      AppLogger.error('Backupmap kiezen mislukt', error: e, stackTrace: stackTrace);
      if (mounted) _showError(AppLocalizations.of(context).konInstellingenNietOpslaan);
    }
  }

  /// Leest een instelling als bool met fallback.
  bool _settingBool(String key, {bool fallback = true}) {
    final v = _settings?[key];
    if (v == null) return fallback;
    final s = v.toString().toLowerCase();
    if (s == '1' || s == 'true') return true;
    if (s == '0' || s == 'false') return false;
    return fallback;
  }

  /// Schrijft een instelling direct weg (zonder op "Opslaan" te wachten) en
  /// plant de herinneringen opnieuw. Zo hoort de gebruiker meteen resultaat,
  /// en blijft de planning in sync met wat er in beeld staat.
  Future<void> _setCheckinSetting(String key, Object value) async {
    try {
      final existing = await db.getSettings();
      final merged = Map<String, dynamic>.from(existing ?? {});
      merged[key] = value;
      await db.updateSettingsMap(merged);
      if (mounted) setState(() => _settings = merged);
      await NotificationHelper.instance.rescheduleCheckinReminders();
      if (mounted) {
        // Meld ook meteen wanneer de eerste melding komt. Zonder dit lijkt een
        // tijd die vandaag al voorbij is op een storing.
        final l10n = AppLocalizations.of(context);
        final volgende = NotificationHelper.volgendeMoment(value.toString());
        _showSuccess(volgende.morgen
            ? l10n.volgendeHerinneringMorgen(value.toString())
            : l10n.volgendeHerinneringVandaag(value.toString()));
      }
    } catch (e, stackTrace) {
      AppLogger.error('Check-in instelling opslaan mislukt', error: e, stackTrace: stackTrace);
      if (mounted) _showError(AppLocalizations.of(context).konInstellingenNietOpslaan);
    }
  }

  /// Schakelt het wekelijkse weekoverzicht (zondag 20:00) aan of uit.
  Future<void> _setWeekDigestSetting(bool aan) async {
    try {
      final existing = await db.getSettings();
      final merged = Map<String, dynamic>.from(existing ?? {});
      merged[NotificationHelper.weekDigestAanKey] = aan ? '1' : '0';
      await db.updateSettingsMap(merged);
      if (mounted) setState(() => _settings = merged);
      await NotificationHelper.instance.rescheduleWeekDigest();
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        _showSuccess(aan ? l10n.weekDigestIngepland : l10n.weekDigestUitgezet);
      }
    } catch (e, stackTrace) {
      AppLogger.error('Weekoverzicht instelling opslaan mislukt',
          error: e, stackTrace: stackTrace);
      if (mounted) _showError(AppLocalizations.of(context).konInstellingenNietOpslaan);
    }
  }

  /// Twee rijen: aan/uit + tijd per check-in.
  Widget _buildCheckinReminders() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppLocalizations.of(context).checkinHerinneringenUitleg,
          style: TextStyle(fontSize: 13, color: Theme.of(context).textTheme.bodySmall?.color),
        ),
        const SizedBox(height: 4),
        Text(
          '${AppLocalizations.of(context).tijdzone}: ${NotificationHelper.tijdzoneNaam}',
          style: TextStyle(fontSize: 12, color: Theme.of(context).textTheme.bodySmall?.color),
        ),
        const SizedBox(height: 12),
        _buildCheckinRow(
          label: AppLocalizations.of(context).ochtendHerinnering,
          icon: Icons.wb_sunny_outlined,
          aanKey: 'notif_ochtend_aan',
          tijdKey: 'notif_ochtend_tijd',
          defaultTijd: NotificationHelper.defaultOchtendTijd,
        ),
        const SizedBox(height: 8),
        _buildCheckinRow(
          label: AppLocalizations.of(context).avondHerinnering,
          icon: Icons.nights_stay_outlined,
          aanKey: 'notif_avond_aan',
          tijdKey: 'notif_avond_tijd',
          defaultTijd: NotificationHelper.defaultAvondTijd,
        ),
        const SizedBox(height: 8),
        _buildCheckinRow(
          label: AppLocalizations.of(context).bedtijdVraag,
          icon: Icons.bedtime_outlined,
          aanKey: 'notif_bedtijd_aan',
          tijdKey: 'notif_bedtijd_tijd',
          defaultTijd: NotificationHelper.defaultBedtijdTijd,
        ),
        const SizedBox(height: 8),
        _buildWeekDigestRow(),
      ],
    );
  }

  /// Eén regel: schakel het wekelijkse weekoverzicht (zondag 20:00) aan/uit.
  Widget _buildWeekDigestRow() {
    final aan = _settingBool(NotificationHelper.weekDigestAanKey);
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.smallRadius),
        border: Border.all(
          color: aan
              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.4)
              : Theme.of(context).dividerColor,
        ),
      ),
      child: SwitchListTile(
        value: aan,
        onChanged: (v) => _setWeekDigestSetting(v),
        secondary: Icon(Icons.calendar_view_week_outlined,
            color: aan
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outline),
        title: Text(AppLocalizations.of(context).weekDigestTitel,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        subtitle: Text(AppLocalizations.of(context).weekDigestSubtitel,
            style: const TextStyle(fontSize: 12)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      ),
    );
  }

  Widget _buildCheckinRow({
    required String label,
    required IconData icon,
    required String aanKey,
    required String tijdKey,
    required String defaultTijd,
  }) {
    final aan = _settingBool(aanKey);
    final tijd = _settings?[tijdKey]?.toString() ?? defaultTijd;

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.smallRadius),
        border: Border.all(
          color: aan
              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.4)
              : Theme.of(context).dividerColor,
        ),
      ),
      child: Column(
        children: [
          SwitchListTile(
            value: aan,
            onChanged: (v) => _setCheckinSetting(aanKey, v ? '1' : '0'),
            secondary: Icon(icon,
                color: aan
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outline),
            title: Text(label,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          ),
          if (aan) ...[
            Divider(height: 1, color: Theme.of(context).dividerColor),
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              title: Text(AppLocalizations.of(context).herinneringTijd,
                  style: const TextStyle(fontSize: 14)),
              trailing: Text(
                tijd,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              onTap: () => _showTimePicker(label, tijdKey,
                  onSaved: (tijd) => _setCheckinSetting(tijdKey, tijd)),
            ),
            // Terugkoppeling WANNEER de melding echt afgaat. Zonder deze regel
            // lijkt het instellen van een tijd die vandaag al voorbij is op een
            // storing: er gebeurt niets, want de melding gaat naar morgen.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  Icon(Icons.schedule,
                      size: 14,
                      color: NotificationHelper.volgendeMoment(tijd).morgen
                          ? AppTheme.warning
                          : Theme.of(context).textTheme.bodySmall?.color),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      NotificationHelper.volgendeMoment(tijd).morgen
                          ? AppLocalizations.of(context).volgendeHerinneringMorgen(tijd)
                          : AppLocalizations.of(context).volgendeHerinneringVandaag(tijd),
                      style: TextStyle(
                        fontSize: 12,
                        color: NotificationHelper.volgendeMoment(tijd).morgen
                            ? AppTheme.warning
                            : Theme.of(context).textTheme.bodySmall?.color,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.primary,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Widget _buildThemeSelector() {
    final options = [
      (ThemeMode.system, Icons.brightness_auto, AppLocalizations.of(context).systeem),
      (ThemeMode.light, Icons.brightness_5, AppLocalizations.of(context).licht),
      (ThemeMode.dark, Icons.brightness_2, AppLocalizations.of(context).donker),
    ];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.smallRadius),
        border: AppTheme.cardBorder(context),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context).weergaveModus,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal),
          ),
          const SizedBox(height: 12),
          SegmentedButton<ThemeMode>(
            style: const ButtonStyle(
              visualDensity: VisualDensity.comfortable,
            ),
            selected: {_themeMode},
            onSelectionChanged: (selected) {
              final mode = selected.first;
              setState(() => _themeMode = mode);
              RitmeApp.of(context)?.setThemeMode(mode);
            },
            segments: options
                .map(
                  (o) => ButtonSegment<ThemeMode>(
                    value: o.$1,
                    icon: Icon(o.$2, size: 18),
                    label: Text(o.$3),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField(String label, TextEditingController controller,
      {ValueChanged<String>? onChanged, VoidCallback? onEditingAfgerond}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.smallRadius),
        border: AppTheme.cardBorder(context),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        onEditingComplete: onEditingAfgerond,
        onTapOutside: (_) => onEditingAfgerond?.call(),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: Theme.of(context).colorScheme.onSurface),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppTheme.smallRadius),
            borderSide: BorderSide.none,
          ),
          filled: true,
          fillColor: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
        style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 16),
      ),
    );
  }

  Widget _buildTimeField(String label, String key,
      {Future<void> Function(String tijd)? onSaved}) {
    final timeValue = _settings?[key]?.toString() ?? '--:--';
    
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.smallRadius),
        border: AppTheme.cardBorder(context),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ListTile(
        title: Text(
          label,
          style: TextStyle(color: Theme.of(context).textTheme.bodyMedium?.color, fontSize: 14),
        ),
        subtitle: Text(
          timeValue,
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        trailing: Icon(Icons.access_time, color: Theme.of(context).colorScheme.primary),
        onTap: () => _showTimePicker(label, key, onSaved: onSaved),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
      ),
    );
  }

  Widget _buildActionButton(String label, VoidCallback onPressed) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.arrow_forward_ios, size: 14),
        label: Text(label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.w600,
              fontSize: 16,
            )),
        style: ElevatedButton.styleFrom(
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
          elevation: 0,
        ),
      ),
    );
  }
}
