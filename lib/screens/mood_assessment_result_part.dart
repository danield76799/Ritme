part of 'mood_assessment_screen.dart';

class _ResultStep extends StatefulWidget {
  final MoodScoreResult? result;
  final VoidCallback onContinue;
  const _ResultStep({
    super.key,
    required this.result,
    required this.onContinue,
  });

  @override
  State<_ResultStep> createState() => _ResultStepState();
}

class _ResultStepState extends State<_ResultStep>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _gauge;
  late final Animation<double> _fade1;
  late final Animation<double> _fade2;
  late final Animation<double> _fade3;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..forward();
    _gauge = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.75, curve: Curves.easeOutCubic),
    );
    _fade1 = _fade(0.0);
    _fade2 = _fade(0.30);
    _fade3 = _fade(0.55);
  }

  Animation<double> _fade(double begin) => CurvedAnimation(
        parent: _controller,
        curve: Interval(begin, begin + 0.45, curve: Curves.easeOutCubic),
      );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _scoreColor(double t) {
    const c0 = Color(0xFF3F51B5); // diep blauw (laag)
    const c1 = Color(0xFF26A69A); // teal (neutraal)
    const c2 = Color(0xFFF9A825); // amber (hoog)
    const c3 = Color(0xFFE53935); // rood (zeer hoog)
    if (t < 0.38) return Color.lerp(c0, c1, t / 0.38)!;
    if (t < 0.62) return c1;
    if (t < 0.85) return Color.lerp(c1, c2, (t - 0.62) / 0.23)!;
    return Color.lerp(c2, c3, (t - 0.85) / 0.15)!;
  }

  String _moodLabel(BuildContext context, int score) {
    final l10n = AppLocalizations.of(context);
    switch (score) {
      case 4:
        return l10n.stemmingsCheckOptieExtreemPositief;
      case 3:
        return l10n.stemmingsCheckOptiePositiefHoog;
      case 2:
        return l10n.stemmingsCheckOptiePositiefMatig;
      case 1:
        return l10n.stemmingsCheckOptieLichtPositief;
      case 0:
        return l10n.stemmingsCheckOptieNeutraal;
      case -1:
        return l10n.stemmingsCheckOptieLichtNegatief;
      case -2:
        return l10n.stemmingsCheckOptieNegatiefMatig;
      case -3:
        return l10n.stemmingsCheckOptieNegatiefHoog;
      default:
        return l10n.stemmingsCheckOptieExtreemNegatief;
    }
  }

  Color _tagColor(BipolarTag tag, ThemeData theme) {
    switch (tag) {
      case BipolarTag.maniaShift:
      case BipolarTag.probableMania:
      case BipolarTag.sleepReductionAlone:
      case BipolarTag.positiveLifeEventTrigger:
        return const Color(0xFFB45309); // amber-700, leesbaar op beide
      case BipolarTag.depressionShift:
      case BipolarTag.probableDepression:
      case BipolarTag.negativeLifeEventTrigger:
        return const Color(0xFF3949AB); // indigo-600
      case BipolarTag.mixedEpisode:
      case BipolarTag.opposingSignals:
        return const Color(0xFF6A3FB5); // paars
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tags = widget.result?.bipolarTags ?? const <BipolarTag>[];
    final score = widget.result?.ritmeScore ?? 0;
    final frac = ((score + 4) / 8.0).clamp(0.0, 1.0);
    final accent = _scoreColor(frac);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Hero: gauge met score ───────────────────────────────
          FadeTransition(
            opacity: _fade1,
            child: _StaggeredSlide(
              animation: _fade1,
              child: Container(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppTheme.largeRadius),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      accent.withValues(alpha: 0.30),
                      accent.withValues(alpha: 0.08),
                    ],
                  ),
                  border: Border.all(color: accent.withValues(alpha: 0.45)),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(Icons.auto_awesome, size: 18, color: accent),
                        const SizedBox(width: 8),
                        Text(
                          l10n.stemmingsCheckSuccesTitel,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                            color: accent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    SizedBox(
                      height: 100,
                      child: AnimatedBuilder(
                        animation: _gauge,
                        builder: (context, _) => CustomPaint(
                          size: Size.infinite,
                          painter: _MoodGaugePainter(
                            progress: _gauge.value * frac,
                            trackColor: theme.colorScheme.outline.withValues(
                              alpha: 0.35,
                            ),
                          ),
                        ),
                      ),
                    ),
                    AnimatedBuilder(
                      animation: _gauge,
                      builder: (context, _) {
                        final shown = (_gauge.value * score).round();
                        return Text(
                          shown >= 0 ? '+$shown' : '$shown',
                          style: TextStyle(
                            fontSize: 44,
                            height: 1,
                            fontWeight: FontWeight.w800,
                            color: accent,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _moodLabel(context, score),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // ── Analyse / tags ───────────────────────────────────────
          FadeTransition(
            opacity: _fade2,
            child: _StaggeredSlide(
              animation: _fade2,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AppTheme.smallRadius),
                  border: Border.all(color: theme.dividerColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.psychology_outlined,
                          size: 20,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          l10n.stemmingsCheckAnalyseTitel,
                          style: theme.textTheme.titleMedium,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (tags.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          l10n.stemmingsCheckAnalyseGeen,
                          style: theme.textTheme.bodyMedium,
                        ),
                      )
                    else
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: tags.map((tag) {
                          final color = _tagColor(tag, theme);
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.15),
                              border: Border.all(
                                color: color.withValues(alpha: 0.6),
                              ),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.info_outline,
                                  size: 14,
                                  color: color,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  tag.localizedLabel(l10n),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: color,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    const SizedBox(height: 10),
                    Text(
                      l10n.stemmingsCheckAnalyseTip,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // ── Knoppen ──────────────────────────────────────────────
          FadeTransition(
            opacity: _fade3,
            child: _StaggeredSlide(
              animation: _fade3,
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.stemmingsCheckSluiten),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: widget.onContinue,
                      icon: const Icon(Icons.check_rounded),
                      label: Text(l10n.stemmingsCheckSuccesDoorNaar),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fade + slide omhoog voor staggered entrance.
class _StaggeredSlide extends StatelessWidget {
  final Animation<double> animation;
  final Widget child;

  const _StaggeredSlide({required this.animation, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) => Opacity(
        opacity: animation.value,
        child: Transform.translate(
          offset: Offset(0, 24 * (1 - animation.value)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// 270°-boog die het stemmingsresultaat toont (blauw → teal → amber → rood).
class _MoodGaugePainter extends CustomPainter {
  final double progress; // 0..1
  final Color trackColor;

  const _MoodGaugePainter({required this.progress, required this.trackColor});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.86);
    final radius = size.height * 0.78;
    final strokeWidth = size.height * 0.16;
    const startAngle = math.pi * 0.75;
    const sweep = math.pi * 1.5;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth
      ..color = trackColor;
    canvas.drawArc(rect, startAngle, sweep, false, track);

    if (progress <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth
      ..shader = const SweepGradient(
        startAngle: startAngle,
        endAngle: startAngle + sweep,
        colors: [
          Color(0xFF3F51B5),
          Color(0xFF26A69A),
          Color(0xFFF9A825),
          Color(0xFFE53935),
        ],
        stops: [0.0, 0.38, 0.66, 1.0],
      ).createShader(rect);
    canvas.drawArc(rect, startAngle, sweep * progress, false, arc);

    // Knopje op het einde van de gevulde boog.
    final endAngle = startAngle + sweep * progress;
    final knob = Offset(
      center.dx + radius * math.cos(endAngle),
      center.dy + radius * math.sin(endAngle),
    );
    canvas.drawCircle(
      knob,
      strokeWidth * 0.42,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      knob,
      strokeWidth * 0.42,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF263238).withValues(alpha: 0.25),
    );
  }

  @override
  bool shouldRepaint(covariant _MoodGaugePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.trackColor != trackColor;
}
