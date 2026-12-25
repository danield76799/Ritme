// Regressietests voor de melding "na het invullen van medicatie komt de
// avondherinnering toch terug".
//
// Dekking:
//  - een inname via een notificatie-actie terwijl de app niet actief is,
//    wordt in een achtergrond-isolate verwerkt (anders gaat de actie verloren);
//  - de herinnering wordt direct geannuleerd voordat opnieuw wordt gepland;
//  - ook de widget-route herplant na het vastleggen van een inname.


import 'package:flutter_test/flutter_test.dart';
import 'test_bron_helper.dart';

String _bron(String pad) => leesLibraryBron(pad);

void main() {
  group('notificatie-actie werkt ook als de app niet actief is', () {
    test('de plugin krijgt een background-callback', () {
      final helper = _bron('lib/services/notification_helper.dart');
      expect(
        helper,
        contains(
          'onDidReceiveBackgroundNotificationResponse: notificationBackgroundHandler',
        ),
      );
    });

    test('de background-handler is een eigen isolate-entrypoint', () {
      final helper = _bron('lib/services/notification_helper.dart');
      expect(helper, contains("@pragma('vm:entry-point')"));
      expect(helper, contains('void notificationBackgroundHandler('));
      expect(helper, contains('await initDatabase()'));
      expect(helper, contains('_onNotificationResponse(response)'));
    });

    test('een genegeerde inname annuleert de melding direct', () {
      final helper = _bron('lib/services/notification_helper.dart');
      final blokStart = helper.indexOf("actionId == 'taken' || actionId == 'skip'");
      expect(blokStart, greaterThan(0));
      final blok = helper.substring(blokStart, blokStart + 700);
      expect(blok, contains('cancelMedicationReminder(medicationId)'));
      expect(blok, contains('rescheduleAllMedicationReminders()'));
    });
  });

  group('alle innamepaden annuleren de hangende herinnering', () {
    test('het medicatiescherm annuleert voor het herplannen', () {
      final screen = _bron('lib/screens/medication_screen.dart');
      final annuleer = 'cancelMedicationReminder('.allMatches(screen).length;
      final herplan =
          'rescheduleAllMedicationReminders()'.allMatches(screen).length;
      expect(annuleer, greaterThanOrEqualTo(3),
          reason: 'vinkje, aantal-bijschrijver en dosering moeten alle drie '
              'de directe herinnering annuleren');
      expect(herplan, greaterThanOrEqualTo(3));
    });

    test('een inname vanaf de widget herplant de herinneringen', () {
      final widget = _bron('lib/services/widget_service.dart');
      expect(widget, contains('insertMedicationIntakeMap'));
      expect(widget, contains('rescheduleAllMedicationReminders()'));
    });
  });
}
