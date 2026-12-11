import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Eén stap van een bipolaire schaal (bijv. −4..+4).
class SchaalOptie {
  /// Waarde van de stap: +4..−4 of 3..−3.
  final double value;

  /// Korte naam voor op het pilletje (bijv. "Somber", "Geen behoefte").
  final String label;

  /// Volledige toelichting; wordt onder de rij getoond als de stap gekozen is.
  final String? beschrijving;

  /// Signaalkleur van de stap (bestaande schaal-kleuren, geen nieuw palet).
  final Color color;

  const SchaalOptie({
    required this.value,
    required this.label,
    this.beschrijving,
    required this.color,
  });
}

/// Compacte kiezer voor een bipolaire schaal.
///
/// Negen volle optie-rijen kosten zo'n 700 px scrollen per vraag; dit zijn
/// pilletjes met de waarde en de korte naam, plus de volledige toelichting van
/// de gekozen stap eronder. De richting/ankers blijven in de ondertitel van de
/// vraag staan. Kleur is nooit de enige informatiedrager: het getal staat
/// altijd op het pilletje.
class SchaalKiezer extends StatelessWidget {
  final List<SchaalOptie> opties;
  final double? selected;
  final ValueChanged<double> onChanged;

  const SchaalKiezer({
    super.key,
    required this.opties,
    required this.selected,
    required this.onChanged,
  });

  /// Waardelabel met expliciet teken: +4, +3 … 0 … −3, −4.
  static String waardeLabel(double value) =>
      value > 0 ? '+${value.round()}' : '${value.round()}';

  @override
  Widget build(BuildContext context) {
    SchaalOptie? gekozen;
    for (final o in opties) {
      if (o.value == selected) {
        gekozen = o;
        break;
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final o in opties)
              _SchaalPil(
                optie: o,
                isSelected: o.value == selected,
                onTap: () => onChanged(o.value),
              ),
          ],
        ),
        if (gekozen != null) ...[
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: gekozen.color,
                ),
              ),
              const SizedBox(width: 8),
              // Ondertitel-tekst naast/onder de keuze: maximaal twee regels.
              Expanded(
                child: Text(
                  gekozen.beschrijving ?? gekozen.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primaryText(context),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _SchaalPil extends StatelessWidget {
  final SchaalOptie optie;
  final bool isSelected;
  final VoidCallback onTap;

  const _SchaalPil({
    required this.optie,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isSelected,
      label: '${SchaalKiezer.waardeLabel(optie.value)}, ${optie.label}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minWidth: 64),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isSelected
                  ? optie.color.withValues(alpha: 0.15)
                  : Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected ? optie.color : Theme.of(context).dividerColor,
                width: isSelected ? 2 : 1,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  SchaalKiezer.waardeLabel(optie.value),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                    color: AppTheme.primaryText(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  optie.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.secondaryText(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
