// Regressietests: na ELK invoerpad dat een medicatie-inname vastlegt moet de
// herinnering van vandaag opnieuw gepland worden.
//
// Waarom: alleen _toggleIntake (het vinkje) herplande. Wie de dosis via het
// aantal-bijschrijvertje of via de doseringsbevestiging invulde, kreeg de
// herinnering alsnog ("De reminder komt nog steeds, ook als ik medicatie al
// ingevuld heb"). De herplanning is wat vandaag overslaat (zie
// _medHandledToday in notification_helper.dart).
//
// Ook de datumnotatie staat hier vast: medication_screen legt vast met
// DateFormat('yyyy-MM-dd') en _medHandledToday leest met
// CheckinStatus.dateKey — die moeten blijven matchen, ook voor
// enkelligcijferige maanden/dagen.


import 'package:flutter_test/flutter_test.dart';

import 'package:ritme/utils/checkin_status.dart';
import 'test_bron_helper.dart';

String _bron(String pad) => leesLibraryBron(pad);

/// De tekst van één methode uit de bron (tot de volgende declaratie).
String _methode(String bron, String naam) {
  final start = bron.indexOf(naam);
  if (start < 0) return '';
  final volgende = bron.indexOf('  Future<', start + naam.length);
  return volgende < 0 ? bron.substring(start) : bron.substring(start, volgende);
}

void main() {
  late String screen;

  setUpAll(() {
    screen = _bron('lib/screens/medication_screen.dart');
  });

  group('elk invoerpad herplant de herinneringen', () {
    test('het vinkje (_toggleIntake) herplant', () {
      final bron = _methode(screen, 'Future<void> _toggleIntake');
      expect(bron, contains('rescheduleAllMedicationReminders()'),
          reason: 'zonder herplanning pingt de herinnering van vandaag nog '
              'nadat de dosis is afgevinkt');
    });

    test('het aantal-bijschrijvertje (_setPrnCount) herplant', () {
      final bron = _methode(screen, 'Future<void> _setPrnCount');
      expect(bron, contains('insertMedicationIntakeMap'),
          reason: 'deze weg legt de inname vast');
      expect(bron, contains('rescheduleAllMedicationReminders()'),
          reason: 'dit pad herplande niet — precies de gemelde bug: de '
              'herinnering kwam ook als de medicatie al ingevuld was');
    });

    test('de doseringsbevestiging herplant', () {
      // De bevestigingsmethode bevat de opslaan-met-bevestigde-dosering.
      final opslaan = screen.indexOf("'dosering': confirmed,");
      expect(opslaan, greaterThan(0));
      final naOp = screen.substring(opslaan, opslaan + 600);
      expect(naOp, contains('rescheduleAllMedicationReminders()'),
          reason: 'ook een bevestigde dosering telt als ingevuld');
    });

    test('elke intake-opslaan wordt gevolgd door een herplanning', () {
      // Drie invoerpaden in het scherm + één in de notificatie-acties
      // (notification_helper.dart); in het scherm moeten het er drie zijn.
      final opslaan = 'insertMedicationIntakeMap'.allMatches(screen).length;
      final herplan =
          'rescheduleAllMedicationReminders()'.allMatches(screen).length;
      expect(opslaan, 3, reason: 'verwacht: vinkje, aantal en dosering');
      expect(herplan, greaterThanOrEqualTo(opslaan),
          reason: 'elke opslaan moet herplannen');
    });
  });

  group('de datumnotatie matcht tussen scherm en herinnering', () {
    test('CheckinStatus.dateKey padded naar yyyy-MM-dd', () {
      expect(CheckinStatus.dateKey(DateTime(2026, 1, 3)), '2026-01-03');
      expect(CheckinStatus.dateKey(DateTime(2026, 12, 13)), '2026-12-13');
    });

    test('het medicatiescherm schrijft met exact dat formaat', () {
      expect(screen, contains("DateFormat('yyyy-MM-dd')"),
          reason: 'medication_screen legt vast met dit formaat en '
              '_medHandledToday leest met CheckinStatus.dateKey — wijkt een '
              'van beide af, dan matcht een afgevinkte dosis nooit');
    });
  });
}
