import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'package:ritme/generated/l10n/app_localizations.dart';
import 'package:ritme/utils/dagboek_notities.dart';
import 'package:ritme/widgets/dag_detail_dialog.dart';

/// De dagdetails moeten alle "details" tonen: datum mét jaar (geen
/// ambiguïteet), dagcijfer, dagboektekst en notities met tijdstip.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('nl');
  });

  Future<void> pompDialoog(WidgetTester tester, DagDetailDialog dialog) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('nl'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () =>
                    showDialog<void>(context: context, builder: (_) => dialog),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('toont datum met jaar, dagcijfer, tekst en notities',
      (tester) async {
    final dag = DateTime(2026, 12, 5);
    await pompDialoog(
      tester,
      DagDetailDialog(
        dag: dag,
        cijfer: 4,
        tekst: 'Rustige dag gehad.',
        notities: const [DagboekNotitie(tijd: '15:04', tekst: 'Omslag')],
      ),
    );
    // Datumnootatie volledig: dag + datum + maand + jaar, in het Nederlands.
    expect(
      find.text(DateFormat('EEEE d MMMM yyyy', 'nl').format(dag)),
      findsOneWidget,
    );
    expect(find.text('4'), findsOneWidget); // dagcijfer
    expect(find.text('Rustige dag gehad.'), findsOneWidget); // dagboektekst
    expect(find.text('15:04'), findsOneWidget); // tijdstip van de notitie
    expect(find.text('Omslag'), findsOneWidget); // notitie-tekst
  });

  testWidgets('zonder dagcijfer staat dat er expliciet', (tester) async {
    await pompDialoog(
      tester,
      DagDetailDialog(dag: DateTime(2026, 12, 6), cijfer: 0),
    );
    expect(find.text('Geen dagcijfer'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
