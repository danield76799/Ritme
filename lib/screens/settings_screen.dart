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

part 'settings_widgets_part.dart';
part 'settings_backup_part.dart';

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

  void _updateState(VoidCallback fn) => setState(fn);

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
