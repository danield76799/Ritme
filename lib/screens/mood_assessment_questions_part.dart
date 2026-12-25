part of 'mood_assessment_screen.dart';

class _ProgressBar extends StatelessWidget {
  final int step;
  final int total;
  const _ProgressBar({required this.step, required this.total});

  @override
  Widget build(BuildContext context) {
    final pct = (step.clamp(0, total)) / total;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context).stapXvanY(
              step.clamp(0, total) + (step < 5 ? 1 : 0),
              total,
            ),
            style: const TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: pct,
            backgroundColor: Colors.grey.withValues(alpha: 0.2),
            valueColor: AlwaysStoppedAnimation<Color>(
              Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChoiceOption {
  final String label;
  final double value;
  final Color color;
  const _ChoiceOption({
    required this.label,
    required this.value,
    required this.color,
  });
}

class _ChoiceQuestion extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<_ChoiceOption> options;
  final double? selected;
  final ValueChanged<double> onChanged;

  const _ChoiceQuestion({
    super.key,
    required this.title,
    required this.subtitle,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    // Lange schalen (7+ stappen) worden compact: waarde-pilletjes met de
    // toelichting van de keuze eronder. Korte lijsten houden de volle rijen.
    final compact = options.length >= 7;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.outline,
                ),
          ),
          const SizedBox(height: 16),
          if (compact)
            SchaalKiezer(
              selected: selected,
              onChanged: onChanged,
              opties: [
                for (final o in options)
                  SchaalOptie(
                    value: o.value,
                    label: o.label,
                    beschrijving: o.label,
                    color: o.color,
                  ),
              ],
            )
          else
            for (final opt in options)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _OptionTile(
                  option: opt,
                  isSelected: selected == opt.value,
                  onTap: () => onChanged(opt.value),
                ),
              ),
        ],
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  final _ChoiceOption option;
  final bool isSelected;
  final VoidCallback onTap;

  const _OptionTile({
    required this.option,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppTheme.smallRadius),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? option.color.withValues(alpha: 0.15)
              : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(AppTheme.smallRadius),
          border: Border.all(
            color: isSelected
                ? option.color
                : Theme.of(context).dividerColor,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: option.color,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                option.label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            Text(
              option.value > 0
                  ? '+${option.value.toInt()}'
                  : option.value.toInt().toString(),
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SliderQuestion extends StatelessWidget {
  final String title;
  final String subtitle;
  final String leftLabel;
  final String rightLabel;
  final double value;
  final ValueChanged<double> onChanged;

  const _SliderQuestion({
    super.key,
    required this.title,
    required this.subtitle,
    required this.leftLabel,
    required this.rightLabel,
    required this.value,
    required this.onChanged,
  });

  /// Spreekt uit waar de schuif staat, in gewone mensentaal.
  static String _bandLabel(double v) {
    if (v <= 15) return 'Heel laag';
    if (v <= 35) return 'Laag';
    if (v <= 65) return 'In balans';
    if (v <= 85) return 'Hoog';
    return 'Zeer hoog';
  }

  /// Trek de accentkleur mee van koel (links) naar warm (rechts).
  static Color _bandColor(double v) {
    if (v <= 15) return const Color(0xFF3F51B5);
    if (v <= 35) return const Color(0xFF5C6BC0);
    if (v <= 65) return const Color(0xFF4DB6AC);
    if (v <= 85) return const Color(0xFFFFA726);
    return const Color(0xFFEF6C00);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final band = _bandLabel(value);
    final accent = _bandColor(value);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
          const SizedBox(height: 28),

          // Score-uitlezing boven de slider.
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                style: TextStyle(
                  fontSize: 44,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  color: accent,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                child: Text(value.round().toString()),
              ),
              const SizedBox(width: 10),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
                child: Text(band),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // De bipolaire slider: blauw (depressief) naar oranje (manisch).
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackShape: const _GradientTrackShape(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF3F51B5),
                    Color(0xFF5C6BC0),
                    Color(0xFF8D9BB3),
                    Color(0xFFFFB74D),
                    Color(0xFFEF6C00),
                  ],
                  stops: [0.0, 0.22, 0.5, 0.78, 1.0],
                ),
              ),
              trackHeight: 14,
              thumbShape: const RoundSliderThumbShape(
                enabledThumbRadius: 13,
                elevation: 3,
                pressedElevation: 5,
              ),
              thumbColor: Colors.white,
              overlayColor: accent.withValues(alpha: 0.18),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 24),
            ),
            child: Slider(
              value: value,
              min: 0,
              max: 100,
              onChanged: onChanged,
            ),
          ),
          const SizedBox(height: 10),

          // Eindlabels met icoon.
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.battery_0_bar,
                      size: 18, color: theme.colorScheme.outline),
                  const SizedBox(width: 6),
                  Text(
                    leftLabel,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Text(
                    rightLabel,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.bolt, size: 18, color: theme.colorScheme.outline),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Rounded gradient-track met een subtiele middenstreep voor de bipolaire
/// energieslider.
class _GradientTrackShape extends SliderTrackShape
    with BaseSliderTrackShape {
  final Gradient gradient;

  const _GradientTrackShape({required this.gradient});

  @override
  bool get isRounded => true;

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
  }) {
    final canvas = context.canvas;
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.height / 2),
    );
    canvas.drawRRect(rrect, Paint()..shader = gradient.createShader(rect));
    // Middenstreep = neutraal punt (50%).
    final cx = rect.center.dx;
    canvas.drawLine(
      Offset(cx, rect.top + 3),
      Offset(cx, rect.bottom - 3),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.85)
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }
}

