part of 'morning_checkin_screen.dart';

class _SlaapbehoefteOpties extends StatelessWidget {
  final double? selected;
  final ValueChanged<double> onChanged;

  const _SlaapbehoefteOpties({required this.selected, required this.onChanged});

  /// Bouw het datamodel: score + korte categorienaam + volledige toelichting.
  List<SleepOption> _opties(AppLocalizations l10n) => [
        SleepOption(
          score: 4,
          label: l10n.ochtendSlaapKortPlus4,
          description: l10n.ochtendSlaapOptiePlus4,
        ),
        SleepOption(
          score: 3,
          label: l10n.ochtendSlaapKortPlus3,
          description: l10n.ochtendSlaapOptiePlus3,
        ),
        SleepOption(
          score: 2,
          label: l10n.ochtendSlaapKortPlus2,
          description: l10n.ochtendSlaapOptiePlus2,
        ),
        SleepOption(
          score: 1,
          label: l10n.ochtendSlaapKortPlus1,
          description: l10n.ochtendSlaapOptiePlus1,
        ),
        SleepOption(
          score: 0,
          label: l10n.stemmingsCheckOptieNeutraal,
          description: l10n.stemmingsCheckOptieNeutraal,
        ),
        SleepOption(
          score: -1,
          label: l10n.ochtendSlaapKortMin1,
          description: l10n.ochtendSlaapOptieMin1,
        ),
        SleepOption(
          score: -2,
          label: l10n.ochtendSlaapKortMin2,
          description: l10n.ochtendSlaapOptieMin2,
        ),
        SleepOption(
          score: -3,
          label: l10n.ochtendSlaapKortMin3,
          description: l10n.ochtendSlaapOptieMin3,
        ),
        SleepOption(
          score: -4,
          label: l10n.ochtendSlaapKortMin4,
          description: l10n.ochtendSlaapOptieMin4,
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SchaalKiezer(
      selected: selected,
      onChanged: onChanged,
      opties: [
        for (final o in _opties(l10n))
          SchaalOptie(
            value: o.score.toDouble(),
            label: o.label,
            beschrijving: o.description,
            color: MoodAssessmentScorerColors.slaapbehoefteColor(
              o.score.toDouble(),
            ),
          ),
      ],
    );
  }
}

/// Keuze-opties voor "Hoe heb je geslapen" (1..5).
///
/// Zelfde kaartentaal als de slaapbehoefte, maar met een eigen meetschaal:
/// de badge toont het cijfer met een ster, in de kleur van het niveau.
class _KwaliteitOpties extends StatelessWidget {
  final int? selected;
  final ValueChanged<int> onChanged;

  const _KwaliteitOpties({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final brightness = Theme.of(context).brightness;
    final labels = [
      l10n.ochtendKwaliteit1,
      l10n.ochtendKwaliteit2,
      l10n.ochtendKwaliteit3,
      l10n.ochtendKwaliteit4,
      l10n.ochtendKwaliteit5,
    ];
    final toelichting = [
      l10n.ochtendKwaliteitOmschrijving1,
      l10n.ochtendKwaliteitOmschrijving2,
      l10n.ochtendKwaliteitOmschrijving3,
      l10n.ochtendKwaliteitOmschrijving4,
      l10n.ochtendKwaliteitOmschrijving5,
    ];
    return Column(
      children: List.generate(5, (i) {
        final score = i + 1;
        final isGekozen = selected == score;
        final kleur = kwaliteitKleur(score);
        final vulling = MoodAssessmentScorerColors.badgeVulling(kleur);
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppTheme.borderRadius),
            onTap: () => onChanged(score),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: isGekozen
                    ? kleur.withValues(alpha: 0.14)
                    : (brightness == Brightness.dark
                        ? CheckinAccent.unselectedDark
                        : Theme.of(context).cardColor),
                borderRadius: BorderRadius.circular(AppTheme.borderRadius),
                border: Border.all(
                  color: isGekozen
                      ? kleur
                      : CheckinAccent.unselectedBorder(brightness),
                  width: isGekozen ? 1.5 : 1,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    constraints: const BoxConstraints(minWidth: 40),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(
                      color: isGekozen ? vulling : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppTheme.smallRadius),
                      border: Border.all(
                        color: isGekozen
                            ? vulling
                            : kleur.withValues(alpha: 0.55),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.star_rounded,
                          size: 16,
                          color: isGekozen
                              ? MoodAssessmentScorerColors.tekstOp(vulling)
                              : kleur,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '$score',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: isGekozen
                                ? MoodAssessmentScorerColors.tekstOp(vulling)
                                : (brightness == Brightness.dark
                                    ? Colors.white70
                                    : AppTheme.textMedium),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          labels[i],
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: isGekozen ? FontWeight.w700 : FontWeight.w600,
                            color: brightness == Brightness.dark
                                ? Colors.white
                                : AppTheme.textCharcoal,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          toelichting[i],
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.3,
                            color: brightness == Brightness.dark
                                ? Colors.white70
                                : AppTheme.textMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }
}

/// Datamodel voor één optie in de slaapbehoefte-check-in.
///
/// [score] is de klinische waarde die naar de database gaat (q4_slaapbehoefte).
/// [label] is de korte categorienaam boven de toelichting.
/// [description] is de volledige uitleg zoals eerder in de lange ARB-string zat.
class SleepOption {
  final int score;
  final String label;
  final String description;

  const SleepOption({
    required this.score,
    required this.label,
    required this.description,
  });
}

/// Interactieve keuzekaart voor de slaapbehoefte.
///
/// Elke score toont zijn eigen kleur gedempt (badge-ring + tint; gevuld bij
/// selectie), zodat elk antwoord herkenbaar is. Knoppen en voortgang blijven
/// bij het ene rustige accent (teal): kleur = betekenis, teal = actie.
/// De geselecteerde kaart krijgt een score-tint, een 1.5px rand in de
/// scorekleur en een gevulde badge; de niet-geselecteerde een rustige kaart
/// met een score-getinte badge-ring.
class SleepOptionCard extends StatelessWidget {
  final SleepOption option;
  final bool selected;
  final VoidCallback onTap;

  const SleepOptionCard({
    super.key,
    required this.option,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final scoreKleur =
        MoodAssessmentScorerColors.slaapbehoefteColor(option.score.toDouble());
    final scoreText = MoodAssessmentScorerColors.scoreLabel(option.score.toDouble());

    return Semantics(
      button: true,
      selected: selected,
      label: '$scoreText, ${option.label}',
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.borderRadius),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            // Geselecteerd: subtiele score-tint. Anders: rustige kaart.
            color: selected
                ? scoreKleur.withValues(alpha: 0.12)
                : (brightness == Brightness.dark
                    ? CheckinAccent.unselectedDark
                    : Theme.of(context).cardColor),
            borderRadius: BorderRadius.circular(AppTheme.borderRadius),
            border: Border.all(
              color: selected
                  ? scoreKleur
                  : CheckinAccent.unselectedBorder(brightness),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ScoreBadge(text: scoreText, selected: selected, kleur: scoreKleur),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.label,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                        color: brightness == Brightness.dark
                            ? Colors.white
                            : AppTheme.textCharcoal,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      option.description,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.3,
                        color: brightness == Brightness.dark
                            ? Colors.white70
                            : AppTheme.textMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Score-badge links op de kaart. Ring altijd in de scorekleur, gevuld in de
/// scorekleur zodra de optie geselecteerd is, anders een rustige omtrek.
class _ScoreBadge extends StatelessWidget {
  final String text;
  final bool selected;
  final Color kleur;

  const _ScoreBadge({required this.text, required this.selected, required this.kleur});

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final vulling = MoodAssessmentScorerColors.badgeVulling(kleur);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      constraints: const BoxConstraints(minWidth: 40),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: selected ? vulling : Colors.transparent,
        borderRadius: BorderRadius.circular(AppTheme.smallRadius),
        border: Border.all(
          color: selected ? vulling : kleur.withValues(alpha: 0.55),
          width: 1,
        ),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: selected
              ? MoodAssessmentScorerColors.tekstOp(vulling)
              : (brightness == Brightness.dark
                  ? Colors.white70
                  : AppTheme.textMedium),
        ),
      ),
    );
  }
}

