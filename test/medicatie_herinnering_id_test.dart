// Regressietests: medicatie-herinneringen moeten de MEDICATIE-config-id
// (medication_id) gebruiken, nooit de schedule-id.
//
// Waarom: de medication_schedule-box heeft een eigen sleutelreeks
// (_nieuweSleutel per box). De herplanning-pad gaf de schedule-id door aan
// scheduleMedicationReminder, waardoor payload en _medHandledToday met die
// schedule-id werkten terwijl medication_intakes op medication_id staat.
// Gevolg: _medHandledToday matchte nooit → de herinnering pingte ook nadat
// je de dosis had afgevinkt, en de "Genomen"-actie noteerde de intake onder
// de verkeerde id.


import 'package:flutter_test/flutter_test.dart';
import 'test_bron_helper.dart';

String _bron(String pad) => leesLibraryBron(pad);

void main() {
  late String helper;
  late String screen;

  setUpAll(() {
    helper = _bron('lib/services/notification_helper.dart');
    screen = _bron('lib/screens/medication_screen.dart');
  });

  group('scheduleMedicationReminder werkt met de config-id', () {
    test('de parameter heet medicationId, niet id', () {
      expect(helper, contains('required int medicationId'),
          reason: 'de planningsfunctie moet de config-id eisen; een '
              'anonieme `id`-parameter nodigt uit tot het doorgeven van de '
              'schedule-id');
    });

    test('_medHandledToday krijgt de config-id', () {
      expect(helper, contains('_medHandledToday(medicationId)'),
          reason: '_medHandledToday vergelijkt met medication_intakes.'
              'medication_id — met de schedule-id matchte dit nooit en '
              'pingte de herinnering na afvinken');
      expect(RegExp(r'_medHandledToday\(id\)').hasMatch(helper), isFalse,
          reason: 'de schedule-id/lokale-id variant brengt de bug terug');
    });

    test('de payload draagt de config-id', () {
      final payloads = RegExp(r"payload: 'medication:\$\w+'")
          .allMatches(helper)
          .map((m) => m.group(0))
          .toList();
      expect(payloads, isNotEmpty, reason: 'er moet een medication-payload zijn');
      for (final p in payloads) {
        expect(p, contains('\$medicationId'),
            reason: 'de "Genomen"-actie parse-t de payload terug tot '
                'medication_id; met de schedule-id noteerde die de intake '
                'onder een id dat nergens matcht');
      }
    });

    test('de notificatie-id is afgeleid van de config-id', () {
      expect(helper, contains('(medicationId % 90000) + 10000'),
          reason: 'cancelMedicationReminder rekent met de config-id; met de '
              'schedule-id werd de verkeerde notificatie geannuleerd');
    });

    test('herplanning geeft medication_id door, niet schedule-id', () {
      expect(helper, contains('medicationId: medicationId'),
          reason: 'rescheduleAllMedicationReminders leest medication_id uit '
              'het schema — dat is de id die intakes en annulering gebruiken');
      expect(RegExp(r'scheduleMedicationReminder\(\s*id: id').hasMatch(helper),
          isFalse,
          reason: 'de schedule-id aanroep is de oorzaak van de bug geweest');
    });

    test('medicatiescherm geeft de config-id door bij toevoegen/wijzigen', () {
      expect(screen, contains('medicationId: id'),
          reason: 'bij toevoegen is `id` de vers opgeslagen config-id');
      expect(screen, contains('medicationId: configId'),
          reason: 'bij het wijzigen van de tijd is configId de config-id');
    });
  });
}
