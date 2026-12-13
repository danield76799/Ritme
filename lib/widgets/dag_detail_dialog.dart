import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../generated/l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../utils/dagboek_notities.dart';

/// Detaildialoog voor één dag: volledige datum (met jaar — de notatie uit de
/// klacht: altijd duidelijk welke dag het is), dagcijfer, dagboektekst en de
/// tijdgenoteerde notities van die dag.
class DagDetailDialog extends StatelessWidget {
  final DateTime dag;
  final int cijfer;
  final String? tekst;
  final List<DagboekNotitie> notities;

  const DagDetailDialog({
    super.key,
    required this.dag,
    required this.cijfer,
    this.tekst,
    this.notities = const [],
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString().split('_').first;
    final theme = Theme.of(context);
    final dagTekst = (tekst ?? '').trim();

    return AlertDialog(
      title: Text(DateFormat('EEEE d MMMM yyyy', locale).format(dag)),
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
            if (dagTekst.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AppTheme.smallRadius),
                  border: AppTheme.cardBorder(context),
                ),
                child: Text(dagTekst),
              ),
            ],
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
                          color: theme.colorScheme.surfaceContainerHighest,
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
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    );
  }
}
