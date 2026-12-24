import 'dart:async';

import 'package:google_fonts/google_fonts.dart';
import 'package:ritme/theme/app_theme.dart';

import 'helpers/manrope_test_fonts.dart';

/// Globale testconfiguratie voor alle tests onder `test/`.
///
/// Laadt de gebundelde Manrope-fonts vooraf, zet runtime-fetching uit en
/// laat `google_fonts` zijn font-loaders afronden vóór de eerste widgettest,
/// zodat er geen late `fontsChange`-callbacks tijdens teardown achterblijven.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  await laadManropeVoorTests();
  // Activeer beide thema's één keer zodat google_fonts zijn interne
  // FontLoaders (Manrope_regular, Manrope_600, enz.) vóór de tests afrondt.
  AppTheme.lightTheme;
  AppTheme.darkTheme;
  await GoogleFonts.pendingFonts();
  await testMain();
}
