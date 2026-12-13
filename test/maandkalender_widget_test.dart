import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ritme/generated/l10n/app_localizations.dart';
import 'package:ritme/widgets/maandkalender.dart';

/// Widgettest-recept uit de ontwerp-afspraken: 328 px breed met 2× tekst-
/// schaal, en geen overflow-exception.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('nl');
  });

  Future<void> pompMaandkalender(
    WidgetTester tester, {
    required Map<String, int> dagcijfers,
    void Function(DateTime)? onDagGeselecteerd,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('nl'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 328,
              child: Maandkalender(
                maand: DateTime(2026, 9),
                dagcijfers: dagcijfers,
                vandaag: DateTime(2026, 9, 10),
                onDagGeselecteerd: onDagGeselecteerd,
              ),
            ),
          ),
        ),
      ).wrapWithTextScaler(),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('rendert zonder overflow bij 328px en 2× tekst', (tester) async {
    await pompMaandkalender(
      tester,
      dagcijfers: {
        for (var d = 1; d <= 30; d++)
          '2026-09-${d.toString().padLeft(2, '0')}': (d % 5) + 1,
      },
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('dag met cijfer toont dagnummer én cijfer', (tester) async {
    await pompMaandkalender(
      tester,
      dagcijfers: {'2026-09-22': 3},
    );
    // Dag 22 blijft zichtbaar (datum) én toont het dagcijfer eronder. Zoek
    // binnen de cel: dag 3 heet zelf ook '3'.
    final cel = find.byKey(const ValueKey('dagcel-2026-09-22'));
    expect(find.descendant(of: cel, matching: find.text('22')), findsOneWidget);
    expect(find.descendant(of: cel, matching: find.text('3')), findsOneWidget);
  });

  testWidgets('tikken op een dag geeft de juiste datum terug', (tester) async {
    DateTime? gekozen;
    await pompMaandkalender(
      tester,
      dagcijfers: {'2026-09-22': 3},
      onDagGeselecteerd: (dag) => gekozen = dag,
    );
    await tester.tap(find.byKey(const ValueKey('dagcel-2026-09-22')));
    await tester.pump();
    expect(gekozen, DateTime(2026, 9, 22));
  });

  testWidgets('leeg raster tikt niet door zonder callback', (tester) async {
    await pompMaandkalender(tester, dagcijfers: const {});
    await tester.tap(find.byKey(const ValueKey('dagcel-2026-09-01')));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}

extension on Widget {
  /// Tekst opschalen zoals het 2×-recept voorschrijft.
  Widget wrapWithTextScaler() => MediaQuery(
        data: const MediaQueryData(
          size: Size(328, 800),
          textScaler: TextScaler.linear(2.0),
        ),
        child: this,
      );
}
