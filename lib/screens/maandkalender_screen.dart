import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../service_locator.dart';
import '../generated/l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../utils/dagboek_notities.dart';
import '../utils/maandkalender_logica.dart';
import '../widgets/maandkalender.dart';

/// Maandoverzicht van dagcijfers (eMoods-idee: kleurkalender zonder oordeel),
/// met per dag de notities van die dag terug te lezen.
class MaandkalenderScreen extends StatefulWidget {
  const MaandkalenderScreen({super.key});

  @override
  State<MaandkalenderScreen> createState() => _MaandkalenderScreenState();
}

class _MaandkalenderScreenState extends State<MaandkalenderScreen> {
  DateTime _maand = DateTime(DateTime.now().year, DateTime.now().month);
  Map<String, int> _dagcijfers = {};
  Map<String, List<DagboekNotitie>> _notitiesPerDatum = {};
  bool _geladen = false;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    await ensureInitialized();
    final eerste = DateTime(_maand.year, _maand.month, 1);
    final laatste = DateTime(_maand.year, _maand.month + 1, 0);
    final rijen = await db.getDagboekRange(
      datumAlsSleutel(eerste),
      datumAlsSleutel(laatste),
    );
    if (!mounted) return;
    setState(() {
      _dagcijfers = dagcijfersPerDatum(rijen);
      _notitiesPerDatum = {
        for (final rij in rijen)
          (rij['date'] ?? '') as String: notitiesUitTekst(
            rij['notities']?.toString(),
          ),
      };
      _geladen = true;
    });
  }

  void _maandWijzigen(int richting) {
    setState(() {
      _maand = DateTime(_maand.year, _maand.month + richting);
      _geladen = false;
      _dagcijfers = {};
      _notitiesPerDatum = {};
    });
    _laden();
  }

  Future<void> _dagDetails(DateTime dag) async {
    final l10n = AppLocalizations.of(context);
    final sleutel = datumAlsSleutel(dag);
    final cijfer = _dagcijfers[sleutel] ?? 0;
    final notities = _notitiesPerDatum[sleutel] ?? const <DagboekNotitie>[];
    final locale = Localizations.localeOf(context).toString().split('_').first;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(DateFormat('EEEE d MMMM', locale).format(dag)),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (cijfer > 0)
                Row(
                  children: [
                    for (var i = 1; i <= 5; i++)
                      Icon(
                        i <= cijfer ? Icons.star : Icons.star_border,
                        size: 20,
                        color: i <= cijfer ? Colors.amber : Colors.grey,
                      ),
                    const SizedBox(width: 8),
                    Text('$cijfer', style: const TextStyle(fontSize: 16)),
                  ],
                )
              else
                Text(l10n.dagZonderScore),
              if (notities.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  l10n.notities,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                for (final n in notities)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(dialogContext)
                                .colorScheme
                                .surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            n.tijd,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Text(n.tekst)),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(MaterialLocalizations.of(dialogContext).okButtonLabel),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toString().split('_').first;
    final vandaag = DateTime.now();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        titleSpacing: AppTheme.screenPadding,
        title: Text(l10n.maandkalenderTitel),
      ),
      body: SafeArea(
        child: !_geladen
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left),
                          tooltip: l10n.maandkalenderVorige,
                          onPressed: () => _maandWijzigen(-1),
                        ),
                        Text(
                          DateFormat.yMMMM(locale).format(_maand),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right),
                          tooltip: l10n.maandkalenderVolgende,
                          onPressed: () => _maandWijzigen(1),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.25),
                        borderRadius:
                            BorderRadius.circular(AppTheme.smallRadius),
                        border: AppTheme.cardBorder(context),
                      ),
                      child: Maandkalender(
                        maand: _maand,
                        dagcijfers: _dagcijfers,
                        vandaag: vandaag,
                        onDagGeselecteerd: _dagDetails,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      l10n.maandkalenderUitleg,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.mutedTextOn(theme.brightness),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_dagcijfers.isEmpty)
                      Text(
                        l10n.maandkalenderGeenData,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppTheme.mutedTextOn(theme.brightness),
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}
