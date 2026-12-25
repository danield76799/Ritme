part of 'settings_screen.dart';

extension _SettingsBackup on _SettingsScreenState {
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
      if (mounted) _updateState(() => _settings = merged);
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
      if (mounted) _updateState(() => _settings = merged);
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
      if (mounted) _updateState(() => _settings = vers);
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
      if (mounted) _updateState(() => _settings = merged);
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
      if (mounted) _updateState(() => _settings = merged);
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
}
