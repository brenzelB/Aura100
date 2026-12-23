# Aura Quest 1.0.6 — Build 29

Setzt den App-Durchgang vom 23.12.2026 um (PR #3). Gebaut am 23.12.2026 über
den Release-Workflow mit `build_number` 29.

**Vor dem Build:** Die Migrationen `20261223120000_join_codes_and_friend_league.sql`
und `20261223130000_leave_and_hide_when_out.sql` müssen auf dem NAS liegen.
Beide angewendet am 23.12.2026, siehe
[NAS-Dokumentation](../nas/README.md#migrationen-einspielen).

## Was sich gegenüber 1.0.5 (28) ändert

- Home: Serie über alle Quests mit den letzten sieben Tagen, Quest-Symbole.
- Quest-Seite: Karte für heute mit Check-in-Knopf. Der fehlte bei
  Abhak-Quests bisher.
- Friends: Wochenliga nach XP. Bestätigte Freunde sehen dadurch gegenseitig
  ihre Wochen-XP, auch ohne gemeinsame Quest.
- Quests per Code teilen und beitreten, mit Vorschau der Regeln.
- Profil: zwölf Abzeichen.
- Start ohne Internet zeigt die zuletzt geladenen Quests, Check-ins werden
  gespeichert und später übertragen.
- Behoben: Eine gewonnene Last-Man-Standing-Quest verlangte weiter Check-ins.
  Zähl-Quests zählten in Heatmap und Wochenrückblick doppelt. Karten boten
  Check-ins an Ruhetagen und vor dem Start an. Ausgeschiedene konnten eine
  laufende Last-Man-Standing-Quest nicht aus ihrer Liste nehmen.

## Google Play

„Neu in dieser Version“ steht in `deploy/store/play/whatsnew/*.txt`. Diese
Fassung ging noch nicht an Google Play, weil der Dienstkonto-Schlüssel fehlt.

## TestFlight „Was testen“ (von Hand in App Store Connect eintragen)

DE:

```
1.0.6: Serie auf Home, Wochenliga mit Freunden, Quests per Code teilen, Abzeichen, Start ohne Internet. Bitte besonders testen: auf der Quest-Seite einchecken, einen Code teilen und mit einem zweiten Konto beitreten, die App im Flugmodus öffnen und einchecken.
```

EN:

```
1.0.6: streak on Home, weekly friends league, sharing quests by code, badges, opening without a connection. Please test: checking in on the quest page, sharing a code and joining with a second account, opening the app in airplane mode and checking in.
```

## Was diese Fassung nicht enthält

- Questtage in Ortszeit (der Server rechnet weiter in UTC-Tagen).
- Einladungslink oder QR-Code. Der Code wird von Hand eingegeben.
- Offline-Speichern für Stoppuhr- und Fortschrittseinträge.

609 Tests (ohne Golden-Tests) und die Golden-Tests unter Windows waren auf
`main` grün. Auf einem Gerät ist diese Fassung noch nicht gelaufen.
