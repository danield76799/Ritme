part of 'dashboard_screen.dart';

class _SleepPeriodSwitch extends StatelessWidget {
  final _SleepPeriod selected;
  final ValueChanged<_SleepPeriod> onChanged;
  const _SleepPeriodSwitch({required this.selected, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Row(
      children: [
        for (final period in _SleepPeriod.values) ...[
          if (period != _SleepPeriod.values.first) const SizedBox(width: 6),
          Expanded(
            child: _periodPill(
              context,
              label: switch (period) {
                _SleepPeriod.yesterday => l10n.periodYesterday,
                _SleepPeriod.week => l10n.periodWeek,
                _SleepPeriod.fourteenDays => l10n.periodFourteenDays,
              },
              isSelected: period == selected,
              onTap: () => onChanged(period),
              theme: theme,
            ),
          ),
        ],
      ],
    );
  }
  Widget _periodPill(BuildContext context, {required String label, required bool isSelected, required VoidCallback onTap, required ThemeData theme}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? theme.colorScheme.primaryContainer : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(999),
        ),
        alignment: Alignment.center,
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400, color: isSelected ? theme.colorScheme.onPrimaryContainer : AppTheme.secondaryText(context))),
      ),
    );
  }
}

class _StaggeredCard extends StatelessWidget {
  final Animation<double> animation;
  final Widget child;
  const _StaggeredCard({required this.animation, required this.child});
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero).animate(animation),
          child: child,
        ),
      ),
    );
  }
}

class _SecondaryActionButton extends StatelessWidget {
  final IconData icon; final String label; final VoidCallback onTap; final TileAccent accent;
  const _SecondaryActionButton({required this.icon, required this.label, required this.onTap, required this.accent});
  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final accentKleur = accent.colorFor(brightness);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppTheme.tileSurface(context, accentKleur),
            borderRadius: BorderRadius.circular(12),
            border: AppTheme.cardBorder(context),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: accentKleur),
              const SizedBox(width: 8),
              Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: AppTheme.primaryText(context)))),
            ],
          ),
        ),
      ),
    );
  }
}

enum _SleepPeriod { yesterday, week, fourteenDays }
/// Gloeiende cirkel voor de hero-kaart. Puur decoratief: geen interactie,
/// geen tekst. Twee varianten: een heldere kern en een zachte schijn.
class _HeroOrb extends StatelessWidget {
  final double size;
  final Brightness brightness;
  final bool strong;

  const _HeroOrb({required this.size, required this.brightness, this.strong = true});

  @override
  Widget build(BuildContext context) {
    final isDark = brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: isDark
              ? [
                  Colors.white.withValues(alpha: strong ? 0.16 : 0.07),
                  Colors.white.withValues(alpha: 0.0),
                ]
              : [
                  Colors.white.withValues(alpha: strong ? 0.85 : 0.45),
                  Colors.white.withValues(alpha: 0.0),
                ],
        ),
      ),
    );
  }
}

/// Vlammetje in de streak-chip dat zacht pulseert. Kleine, constante
/// beweging die de streak "levend" maakt zonder afleiding.
class _PulsingFlame extends StatefulWidget {
  final Color color;
  final String? semanticLabel;

  const _PulsingFlame({required this.color, this.semanticLabel});

  @override
  State<_PulsingFlame> createState() => _PulsingFlameState();
}

class _PulsingFlameState extends State<_PulsingFlame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _scale = Tween<double>(begin: 0.9, end: 1.18).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scale,
      child: Icon(
        Icons.local_fire_department,
        size: 13,
        color: widget.color,
        semanticLabel: widget.semanticLabel,
      ),
    );
  }
}
