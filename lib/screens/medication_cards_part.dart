part of 'medication_screen.dart';

extension _MedicationCards on _MedicationScreenState {
  Widget _buildMedList() {
    final vast = _configs.where((c) => !_isZoNodig(c)).toList();
    final nodig = _configs.where((c) => _isZoNodig(c)).toList();
    final showHeaders = vast.isNotEmpty && nodig.isNotEmpty;
    final items = <Widget>[
      if (showHeaders && vast.isNotEmpty)
        _sectionHeader(AppLocalizations.of(context).vasteMedicatie),
      for (final c in vast) _buildCompactMedCard(c),
      if (showHeaders && nodig.isNotEmpty) ...[
        const SizedBox(height: 8),
        _sectionHeader(AppLocalizations.of(context).sectieZoNodig,
            subtitle: AppLocalizations.of(context).zoNodigUitleg),
      ] else if (nodig.isNotEmpty) ...[
        _sectionHeader(AppLocalizations.of(context).sectieZoNodig,
            subtitle: AppLocalizations.of(context).zoNodigUitleg),
      ],
      for (final c in nodig) _buildCompactMedCard(c),
      if (_stoppedConfigs.isNotEmpty) ...[
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _sectionHeader(AppLocalizations.of(context).sectieGestopt,
                  subtitle: AppLocalizations.of(context).gestoptUitleg),
            ),
            if (_duplicateGroups.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: TextButton.icon(
                  onPressed: _mergeDuplicates,
                  icon: const Icon(Icons.merge_type, size: 18),
                  label: Text(AppLocalizations.of(context)
                      .duplicatenSamenvoegen(_duplicateGroups.fold<int>(
                          0, (sum, g) => sum + g.verwijderen.length))),
                ),
              ),
          ],
        ),
        for (final c in _stoppedConfigs) _buildStoppedMedCard(c),
      ],
    ];
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          items[i],
        ],
      ],
    );
  }

  Widget _sectionHeader(String title, {String? subtitle}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          if (subtitle != null)
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
        ],
      ),
    );
  }

  /// Alleen-lezen kaart voor gestopte (verwijderde) medicatie: naam +
  /// dosering + 'gestopt'-label en de inname-status voor de getoonde dag.
  /// Zo blijft de historie van de medicatie zichtbaar in eerdere dagen.
  Widget _buildStoppedMedCard(Map<String, dynamic> config) {
    dynamic rawId = config['id'];
    final int? configId = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
    final cs = Theme.of(context).colorScheme;
    final naam = config['naam']?.toString() ?? '';
    final dosering = '${config['dosering'] ?? ''} ${config['eenheid'] ?? ''}'.trim();
    final count = configId == null ? 0 : (_intakesForDay[configId] ?? 0);
    final taken = count > 0;
    final gestoptOp = config['stopped_at']?.toString();
    String? gestoptLabel;
    if (gestoptOp != null && gestoptOp.isNotEmpty) {
      final d = DateTime.tryParse(gestoptOp);
      if (d != null) {
        gestoptLabel = AppLocalizations.of(context).gestoptOp(DateFormat('d MMM y', Localizations.localeOf(context).toString()).format(d));
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 46, height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: cs.surfaceContainerHighest,
                ),
                child: Icon(Icons.medication_rounded, size: 24, color: cs.outline),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      naam,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (dosering.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(dosering, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
                          ),
                        const SizedBox(width: 6),
                        Text(
                          gestoptLabel ?? AppLocalizations.of(context).sectieGestopt,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.outline, letterSpacing: 0.3),
                        ),
                        if (configId != null) ...[
                          const SizedBox(width: 4),
                          InkWell(
                            onTap: () => _wijzigStopDatum(configId, gestoptOp),
                            borderRadius: BorderRadius.circular(6),
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: Icon(Icons.edit_calendar_outlined,
                                  size: 16, color: cs.primary),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                children: [
                  Icon(taken ? Icons.check_circle_rounded : Icons.circle_outlined,
                      size: 26, color: taken ? cs.primary : cs.outline),
                  const SizedBox(height: 2),
                  Text(
                    taken
                        ? AppLocalizations.of(context).medicatieGenomen
                        : AppLocalizations.of(context).medicatieNietGenomen,
                    style: TextStyle(fontSize: 12, color: cs.outline),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: configId == null ? null : () => _reactivateMedication(configId),
                icon: const Icon(Icons.restore_rounded, size: 18),
                label: Text(AppLocalizations.of(context).heractiveer),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Laat een samenvatting zien van de dubbele registraties en
  /// voegt ze samen na bevestiging. Inname-historie blijft bewaard.
  Future<void> _mergeDuplicates() async {
    final groups = [..._duplicateGroups];
    if (groups.isEmpty) return;
    final totaal = groups.fold<int>(0, (sum, g) => sum + g.verwijderen.length);
    final overzicht = groups
        .map((g) => '${g.naam} ${g.dosering} ${g.eenheid}'.trim())
        .join('\n');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context).dubbelsSamenvoegenTitel),
        content: Text(
          '${AppLocalizations.of(context).dubbelsSamenvoegenBody(totaal)}\n\n$overzicht',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppLocalizations.of(context).annuleren),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppLocalizations.of(context).dubbelsSamenvoegenKnop),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final n = await mergeDubbeleMeds(groups);
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).dubbelsSamengevoegd(n)),
            backgroundColor: AppTheme.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e, stackTrace) {
      AppLogger.error('Duplicaten samenvoegen mislukt', error: e, stackTrace: stackTrace);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).konInstellingenNietOpslaan),
            backgroundColor: AppTheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  /// Corrigeert de stopdatum van een gestopt medicijn.
  Future<void> _wijzigStopDatum(int id, String? huidige) async {
    if (!mounted) return;
    final helpTekst = AppLocalizations.of(context).stopDatumWijzigen;
    final nu = DateTime.now();
    final huidigeDatum = DateTime.tryParse(huidige ?? '') ?? nu;
    final gekozen = await showDatePicker(
      context: context,
      initialDate: huidigeDatum.isAfter(nu) ? nu : huidigeDatum,
      firstDate: DateTime(nu.year - 2),
      lastDate: nu,
      helpText: helpTekst,
    );
    if (gekozen == null) return;
    final stopStr =
        '${gekozen.year}-${gekozen.month.toString().padLeft(2, '0')}-${gekozen.day.toString().padLeft(2, '0')}';
    try {
      await db.updateMedicationStopDate(id, stopStr);
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).stopDatumBijgewerkt),
            backgroundColor: AppTheme.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e, stackTrace) {
      AppLogger.error('Stopdatum wijzigen mislukt', error: e, stackTrace: stackTrace);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).konInstellingenNietOpslaan),
            backgroundColor: AppTheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _reactivateMedication(int id) async {
    try {
      await db.reactivateMedicationConfig(id);
      if (!mounted) return;
      await _loadData();
      // Herinneringen opnieuw inplannen is best effort: de UI (en de test)
      // mag hier niet op wachten of op falen.
      try {
        await NotificationHelper.instance.rescheduleAllMedicationReminders();
      } catch (e) {
        AppLogger.error('Herinneringen opnieuw plannen na heractivering mislukt', error: e);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).medicatieHeractiveerd),
          backgroundColor: AppTheme.success,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
        ),
      );
    } catch (e) {
      AppLogger.error('Failed to reactivate medication', error: e);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).heractiveerMislukt),
            backgroundColor: AppTheme.error,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
          ),
        );
      }
    }
  }

  /// Stepper voor zo-nodig-medicatie: − [aantal] +
  Widget _buildPrnStepper(int configId, int count) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _stepButton(
              Icons.remove_rounded,
              count > 0 ? () => _setPrnCount(configId, count - 1) : null,
              cs,
              semanticLabel: '-1',
            ),
            SizedBox(
              width: 44,
              child: Column(
                children: [
                  Text(
                    '$count',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: count > 0 ? cs.primary : cs.outline,
                      height: 1.0,
                    ),
                  ),
                  Text(
                    '×',
                    style: TextStyle(fontSize: 12, color: cs.outline, height: 1.0),
                  ),
                ],
              ),
            ),
            _stepButton(
              Icons.add_rounded,
              () => _setPrnCount(configId, count + 1),
              cs,
              semanticLabel: '+1',
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          count == 0
              ? AppLocalizations.of(context).zoNodig
              : AppLocalizations.of(context).prnVandaagGenomen(count),
          style: TextStyle(fontSize: 12, color: cs.outline),
        ),
      ],
    );
  }

  Widget _stepButton(
    IconData icon,
    VoidCallback? onPressed,
    ColorScheme cs, {
    required String semanticLabel,
  }) {
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: semanticLabel,
      child: Tooltip(
        message: semanticLabel,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(12),
            child: Opacity(
              opacity: onPressed == null ? 0.35 : 1,
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 18, color: cs.primary),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Color _adherentieKleur(int pct) {
    if (pct >= 75) return AppTheme.success;
    if (pct >= 40) return AppTheme.warning;
    return AppTheme.danger(context);
  }

  Widget _buildCompactMedCard(Map<String, dynamic> config) {
    dynamic rawId = config['id'];
    int? configId;
    if (rawId is int) {
      configId = rawId;
    } else if (rawId is String) {
      configId = int.tryParse(rawId);
    }
    if (configId == null) return const SizedBox.shrink();
    int count = _intakesForDay[configId] ?? 0;
    final zoNodig = _isZoNodig(config);
    String name = config['naam']?.toString() ?? AppLocalizations.of(context).onbekend;
    // Per-dag dosering uit intake; anders huidige config (voor nieuwe dagen)
    String dagDosering = _intakeDoseringForDay[configId] ?? config['dosering']?.toString() ?? '';
    String dosage = '$dagDosering ${config['eenheid']?.toString() ?? ''}';
    bool reminderEnabled = (config['reminder_enabled']?.toString() ?? '1') == '1';
    String? reminderTime = config['reminder_time']?.toString();
    final taken = count > 0;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: taken
            ? Theme.of(context).colorScheme.primary.withValues(alpha: isDark ? 0.16 : 0.08)
            : Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: taken
              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.5)
              : Theme.of(context).dividerColor,
          width: taken ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
          children: [
            // Pill-icoon in zachte cirkel; check-vinkje wanneer ingenomen
            Container(
              width: 46, height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: taken ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.primary.withValues(alpha: isDark ? 0.2 : 0.12),
              ),
              child: taken
                  ? Icon(Icons.check_rounded, color: Theme.of(context).colorScheme.onPrimary, size: 26)
                  : Icon(Icons.medication_rounded, color: Theme.of(context).colorScheme.primary, size: 24),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(dosage.trim().isEmpty ? '—' : dosage.trim(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).textTheme.bodySmall?.color ?? AppTheme.textMedium)),
                        ),
                        if (taken) ...[
                          const SizedBox(width: 4),
                          InkWell(
                            onTap: () => _editIntakeDosering(configId!, name, dagDosering),
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              child: Icon(Icons.edit_rounded, size: 14, color: Theme.of(context).colorScheme.primary),
                            ),
                          ),
                        ],
                        const SizedBox(width: 8),
                        if (zoNodig)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.tertiaryContainer.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              AppLocalizations.of(context).zoNodig,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: Theme.of(context).colorScheme.onTertiaryContainer,
                                letterSpacing: 0.3,
                              ),
                            ),
                          )
                        else if (reminderTime != null && reminderEnabled)
                          Icon(Icons.notifications_active_rounded, size: 14, color: Theme.of(context).colorScheme.primary)
                        else
                          Icon(Icons.notifications_off_rounded, size: 14, color: Theme.of(context).colorScheme.outline),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (zoNodig) ...[
              _buildPrnStepper(configId, count),
            ] else ...[
            Column(
              children: [
                // Grote tikbare intake-knop
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _toggleIntake(configId!),
                    borderRadius: BorderRadius.circular(AppTheme.smallRadius),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: taken ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(AppTheme.smallRadius),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            taken ? Icons.check_rounded : Icons.add_rounded,
                            size: 17,
                            color: taken
                                ? Theme.of(context).colorScheme.onPrimary
                                : Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            taken ? AppLocalizations.of(context).medicatieGenomen : AppLocalizations.of(context).medicatieNietGenomen,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: taken
                                  ? Theme.of(context).colorScheme.onPrimary
                                  : Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                // Herinnering-tijd (tappable)
                InkWell(
                  onTap: () => _editMedicationReminderTime(configId!, name, reminderEnabled, reminderTime ?? '08:00'),
                  borderRadius: BorderRadius.circular(AppTheme.smallRadius),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(reminderTime != null ? Icons.access_time_rounded : Icons.access_time,
                            size: 12, color: Theme.of(context).colorScheme.outline),
                        const SizedBox(width: 4),
                        Text(
                          reminderTime ?? AppLocalizations.of(context).stelTijdIn,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: reminderTime != null
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.outline,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            ],
            const SizedBox(width: 4),
            _buildEditBtn(onPressed: () => _editMedication(config, configId!)),
            _buildDeleteBtn(onPressed: () => _stopMedication(configId!, _configName(config))),
          ],
            ),
            if (!zoNodig && _adherentie[configId] != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.show_chart, size: 14, color: _adherentieKleur(_adherentie[configId]!.percentage)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: _adherentie[configId]!.percentage / 100,
                        minHeight: 4,
                        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                        valueColor: AlwaysStoppedAnimation<Color>(_adherentieKleur(_adherentie[configId]!.percentage)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppLocalizations.of(context).adherentieDagen(_adherentie[configId]!.dagen, _adherentie[configId]!.percentage),
                    style: TextStyle(fontSize: 12, color: AppTheme.secondaryText(context)),
                  ),
                ],
              ),
            ],
            if (!zoNodig) ...[
              const SizedBox(height: 8),
              AdherentieHeatmap(
                dagen: berekenAdherentieDagen(
                  intakes: _intakeRange,
                  medicatieId: configId,
                  schedules: _schedules.where((s) {
                    final raw = s['medication_id'];
                    final id = raw is int ? raw : int.tryParse(raw?.toString() ?? '');
                    return id == configId;
                  }).toList(),
                  vandaag: DateTime.now(),
                ),
              ),
            ],
            if (zoNodig) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  PrnWeekBars(
                    waarden: prnPerWeek(
                      intakes: _intakeRange,
                      medicatieId: configId,
                      vandaag: DateTime.now(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '8 wkn',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.secondaryText(context),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEditBtn({required VoidCallback? onPressed}) {
    final label = AppLocalizations.of(context).medicatieWijzigen;
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(AppTheme.smallRadius),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Theme.of(context).colorScheme.primary.withAlpha(25),
              ),
              child: Icon(
                Icons.edit_outlined,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDeleteBtn({required VoidCallback? onPressed}) {
    final label = AppLocalizations.of(context).medicatieStoppenTitel;
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(AppTheme.smallRadius),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.danger(context).withValues(alpha: 0.10),
              ),
              child: Icon(
                Icons.stop_circle_outlined,
                size: 18,
                color: AppTheme.danger(context),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
