import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import '../theme/app_theme.dart';
import '../utils/logger.dart';
import '../generated/l10n/app_localizations.dart';
import 'login_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    try {
      if (Hive.isBoxOpen('settings')) {
        await Hive.box('settings').put('onboarding_done', true);
      }
    } catch (e, stack) {
      AppLogger.warning(
        'Onboarding-status opslaan mislukt',
        error: e,
        stackTrace: stack,
      );
    }
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);

    // De paginateksten staan in de l10n-arb-bestanden: een Engelstalige
    // gebruiker mag geen Nederlandse onboarding te zien.
    final pages = [
      _OnbPage(
        icon: Icons.favorite,
        title: l10n.onboardingWelkomTitel,
        desc: l10n.onboardingWelkomBeschrijving,
      ),
      _OnbPage(
        icon: Icons.wb_sunny_outlined,
        title: l10n.onboardingCheckinTitel,
        desc: l10n.onboardingCheckinBeschrijving,
      ),
      _OnbPage(
        icon: Icons.health_and_safety_outlined,
        title: l10n.onboardingCrisisplanTitel,
        desc: l10n.onboardingCrisisplanBeschrijving,
      ),
    ];

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Stack(
          children: [
            // Decoratieve, niet-interactieve gloed-orbs voor diepte. Puur
            // sfeer: geen tekst, geen interactie, buiten de leesregels.
            const Positioned(top: -70, right: -60, child: _OnbOrb(size: 220, strong: true)),
            const Positioned(bottom: 40, left: -90, child: _OnbOrb(size: 260, strong: false)),
            Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _finish,
                    child: Text(l10n.overslaan),
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    onPageChanged: (i) => setState(() => _index = i),
                    itemCount: pages.length,
                    itemBuilder: (_, i) {
                      final p = pages[i];
                      return Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // Hero-schijf: dagdeel-gradient als gloed achter
                            // het icoon — dezelfde taal als de dashboard-hero.
                            SizedBox(
                              width: 184,
                              height: 184,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Container(
                                    width: 184,
                                    height: 184,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: AppTheme.heroGradient(context),
                                    ),
                                  ),
                                  Container(
                                    width: 128,
                                    height: 128,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: theme.colorScheme.surface,
                                      border: AppTheme.cardBorder(context),
                                    ),
                                    child: Icon(p.icon, size: 56, color: AppTheme.accent(context)),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 28),
                            Text(
                              p.title,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                                color: AppTheme.primaryText(context),
                              ),
                            ),
                            const SizedBox(height: 12),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 320),
                              child: Text(
                                p.desc,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: AppTheme.secondaryText(context),
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(pages.length, (i) => AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: _index == i ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _index == i
                          ? AppTheme.accent(context)
                          : theme.dividerColor,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  )),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        if (_index == pages.length - 1) {
                          _finish();
                        } else {
                          _controller.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
                        }
                      },
                      child: Text(_index == pages.length - 1 ? l10n.aanDeSlag : l10n.volgende),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _OnbPage {
  final IconData icon; final String title; final String desc;
  const _OnbPage({required this.icon, required this.title, required this.desc});
}

/// Decoratieve gloed-cirkel voor het onboarding-scherm. Puur sfeer: geen
/// interactie, geen tekst. Twee varianten: heldere kern of zachte schijn.
class _OnbOrb extends StatelessWidget {
  final double size;
  final bool strong;

  const _OnbOrb({required this.size, this.strong = true});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: isDark
              ? [
                  Colors.white.withValues(alpha: strong ? 0.10 : 0.05),
                  Colors.white.withValues(alpha: 0.0),
                ]
              : [
                  AppTheme.medicalTeal.withValues(alpha: strong ? 0.14 : 0.07),
                  AppTheme.medicalTeal.withValues(alpha: 0.0),
                ],
        ),
      ),
    );
  }
}
