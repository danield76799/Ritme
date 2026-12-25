// Regressietests voor de bedtijdvraag ("Hoe laat ga je vanavond slapen?").
//
// De melding is standaard om 18:30 gepland, slaat een dag over zodra de
// bedtijd al bekend is, en opent het korte invulscherm via /bedtime.


import 'package:flutter_test/flutter_test.dart';
import 'package:ritme/utils/notif_strings.dart';
import 'test_bron_helper.dart';

String _bron(String pad) => leesLibraryBron(pad);

void main() {
  test('de bedtijdmelding stelt de slaapvraag', () {
    final titel = NotifStrings.bedtimeTitle.toLowerCase();
    final body = NotifStrings.bedtimeBody.toLowerCase();
    expect(titel.contains('slapen') || titel.contains('sleep'), isTrue);
    expect(body.contains('bedtijd') || body.contains('bedtime'), isTrue);
  });

  test('bedtijdherinnering heeft een eigen id buiten de andere bereiken', () {
    final helper = _bron('lib/services/notification_helper.dart');
    expect(helper, contains('_bedtijdNotifId = 900003'));
  });

  test('standaardtijd is 18:30', () {
    final helper = _bron('lib/services/notification_helper.dart');
    expect(helper, contains("defaultBedtijdTijd = '18:30'"));
  });

  test('de planner kijkt of de bedtijd van vandaag al bekend is', () {
    final helper = _bron('lib/services/notification_helper.dart');
    expect(helper, contains('CheckinStatus.heeftBedtijd'));
    expect(helper, contains('_scheduleBedtijd'));
  });

  test('tikken op de melding opent /bedtime en die route bestaat', () {
    final helper = _bron('lib/services/notification_helper.dart');
    final main = _bron('lib/main.dart');
    expect(helper, contains('bedtijd:avond'));
    expect(helper, contains("_pendingCheckinRoute = '/bedtime'"));
    expect(main, contains("'/bedtime'"));
    expect(
      main,
      contains('BedtimeQuestionScreen'),
      reason: 'de route moet ook echt naar het invulscherm wijzen',
    );
  });

  test('de instellingen tonen een aparte bedtijdvraag-rij', () {
    final settings = _bron('lib/screens/settings_screen.dart');
    expect(settings, contains("aanKey: 'notif_bedtijd_aan'"));
    expect(settings, contains("tijdKey: 'notif_bedtijd_tijd'"));
  });

  test('het invulscherm slaat bed_time op in de daily_log', () {
    final screen = _bron('lib/screens/bedtime_question_screen.dart');
    expect(screen, contains("log['bed_time']"));
    expect(screen, contains('upsertDailyLog'));
    expect(screen, contains('rescheduleCheckinReminders'));
  });

  test('ochtend check-in heeft een terugvaloptie voor ontbrekende bedtijd', () {
    final screen = _bron('lib/screens/morning_checkin_screen.dart');
    expect(screen, contains('_pickBedTimeYesterday'));
    expect(screen, contains('ochtendBedtijdGisterenInvullen'));
    expect(
      screen,
      contains("merged['bed_time'] = _bedTimeYesterday"),
      reason: 'de ingevulde bedtijd moet ook op de avondrij van gisteren komen',
    );
  });

  test('bedtijd is altijd zichtbaar en aanpasbaar in de ochtend check-in', () {
    final screen = _bron('lib/screens/morning_checkin_screen.dart');
    expect(screen, contains('ActionChip'));
    expect(screen, contains('Icons.edit_outlined'));
    expect(
      screen,
      contains('_bedTimeYesterday ??\n                                l10n.ochtendBedtijdGisterenInvullen'),
      reason: 'de chip toont de bedtijd als die bekend is, anders de invul-actie',
    );
    expect(
      screen.contains('if (_bedTimeYesterday == null)\n                        TextButton.icon'),
      isFalse,
      reason: 'de aanpasactie mag niet meer alleen bij een ontbrekende tijd staan',
    );
  });

  test('de tijdpicker start op de bestaande bedtijd', () {
    final screen = _bron('lib/screens/morning_checkin_screen.dart');
    expect(screen, contains('final huidig = _bedTimeYesterday'));
    expect(screen, contains('initial = TimeOfDay(hour: uur, minute: minuut)'));
  });

  test('een gewijzigde bedtijd overschrijft de geplande avondrij', () {
    final screen = _bron('lib/screens/morning_checkin_screen.dart');
    expect(
      screen.contains("gisterLog == null ||\n              (gisterLog['bed_time']"),
      isFalse,
      reason: 'een later geworden bedtijd moet ook een bestaande avondrij bijwerken',
    );
    expect(screen, contains("merged['bed_time'] = _bedTimeYesterday!;"));
  });
}
