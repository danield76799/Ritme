# Ritme - SRT Tracker

## Over deze app
Ritme is een privacygerichte SRT (Social Rhythm Therapy) en Life Chart tracker in Flutter voor het dagelijks bijhouden van stemming, slaap, sociaal ritme, medicatie, dagboeknotities, voortekenen en crisisplan. Alle gegevens blijven lokaal op het apparaat.

## Belangrijkste functies
- **Dagelijkse check-ins:** ochtend-check-in (slaap & bedtijd), avond-check-in (stemming & dagverloop) en snelle bedtijdvraag
- **Sociaal ritme (SRT):** bijhouden van vaste dagelijkse ankeractiviteiten en ritmescore
- **Medicatie & herinneringen:** vaste en zo-nodig (PRN) medicatie, doseringen, inname-historie en betrouwbare lokale notificaties
- **Dagboek & maandkalender:** tijdgenoteerde notities en maandoverzicht met dagcijfers
- **Voortekenen, episoden & crisisplan:** persoonlijke signaleringslijst, episoderegistratie en direct toegankelijk crisisplan
- **Afspraken & gewicht:** medische afspraken met herinneringen en gewichtslogboek
- **Statistieken & LCM-rapportage:** trends voor stemming/slaap/medicatie en deelbaar rapport (inclusief PDF-export) voor behandelaars
- **Backup & herstel:** automatische en handmatige lokale backups (met Android SAF-mapkeuze)
- **Privacy & beveiliging:** PBKDF2-gehashte PIN-code, biometrische authenticatie, wachttijd bij foute pogingen, automatische hervergrendeling na inactiviteit en `FLAG_SECURE` schermbeveiliging op Android

## Technische details
- **Framework:** Flutter (CI draait op stable `3.47.7`) / Dart 3
- **Lokale opslag:** Hive (Android & Web)
- **Talen:** Nederlands (`nl`) en Engels (`en`) via `flutter gen-l10n`
- **Notificaties:** `flutter_local_notifications` + boot-herstel & `workmanager`

## Testen & CI
Bij elke push en pull request naar `main` draait de workflow [`.github/workflows/ci.yml`](.github/workflows/ci.yml):
- `flutter gen-l10n`
- `flutter analyze --no-fatal-infos`
- `flutter test`

Releases (APK, AAB en Web via GitHub Pages) worden automatisch gebouwd bij een push naar `main`.
