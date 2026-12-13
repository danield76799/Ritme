import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme/app_theme.dart';
import '../utils/maandkalender_logica.dart';

/// Maandrooster met dagcijfers: één cel per dag, kleur én cijfer dragen de
/// informatie (kleur nooit alleen — zie design-afspraken). Geen goed/fout-
/// oordeel: één tint met oplopende dekking, blauw-achtig via het thema.
class Maandkalender extends StatelessWidget {
  final DateTime maand;
  final Map<String, int> dagcijfers;
  final DateTime? vandaag;
  final void Function(DateTime dag)? onDagGeselecteerd;

  const Maandkalender({
    super.key,
    required this.maand,
    required this.dagcijfers,
    this.vandaag,
    this.onDagGeselecteerd,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toString().split('_').first;
    final weken = maandCellen(maand);
    final nu = vandaag ?? DateTime.now();

    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < weekdagCodes.length; i++)
              Expanded(
                child: Center(
                  child: Text(
                    DateFormat.E(locale)
                        .format(DateTime(2024, 1, weekdagCodes[i])),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.mutedTextOn(theme.brightness),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (final week in weken)
          Row(
            children: [
              for (final dag in week)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: dag == null
                        ? const AspectRatio(aspectRatio: 1)
                        : _DagCel(
                            key: ValueKey('dagcel-${datumAlsSleutel(dag)}'),
                            dag: dag,
                            cijfer: dagcijfers[datumAlsSleutel(dag)] ?? 0,
                            isVandaag: dag.year == nu.year &&
                                dag.month == nu.month &&
                                dag.day == nu.day,
                            onTap: onDagGeselecteerd == null
                                ? null
                                : () => onDagGeselecteerd!(dag),
                          ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _DagCel extends StatelessWidget {
  final DateTime dag;
  final int cijfer;
  final bool isVandaag;
  final VoidCallback? onTap;

  const _DagCel({
    super.key,
    required this.dag,
    required this.cijfer,
    required this.isVandaag,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heeftCijfer = cijfer > 0;
    final achtergrond = heeftCijfer
        ? theme.colorScheme.primary
            .withValues(alpha: dagcijferDekking(cijfer))
        : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35);
    final tekstKleur = cijfer >= 4
        ? theme.colorScheme.onPrimary
        : theme.colorScheme.onSurface;

    return AspectRatio(
      aspectRatio: 1,
      child: Material(
        color: achtergrond,
        borderRadius: BorderRadius.circular(AppTheme.smallRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.smallRadius),
          onTap: onTap,
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppTheme.smallRadius),
              border: isVandaag
                  ? Border.all(color: theme.colorScheme.outline, width: 1.5)
                  : null,
            ),
            // Dagnummer altijd zichtbaar (de datum is de primaire
            // informatie); het dagcijfer staat eronder — samen met de kleur.
            // FittedBox voorkomt overflow bij grote tekstschaal.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${dag.day}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight:
                          heeftCijfer ? FontWeight.w400 : FontWeight.w600,
                      color: heeftCijfer
                          ? tekstKleur
                          : AppTheme.mutedTextOn(theme.brightness),
                    ),
                  ),
                  if (heeftCijfer) ...[
                    const SizedBox(height: 1),
                    Text(
                      '$cijfer',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: tekstKleur,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
