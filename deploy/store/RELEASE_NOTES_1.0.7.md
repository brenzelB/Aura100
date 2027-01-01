# Aura Quest 1.0.7 — Build 30

Setzt die Design-Überarbeitung vom 24.12.2026 um (PR #6). Gebaut am 01.01.2027
über den Release-Workflow mit `build_number` 30. Keine neuen Migrationen.

## Was sich gegenüber 1.0.6 (29) ändert

- Ruhigeres Design: ein festes Abstandsraster, weniger Schriftgrößen,
  flache Karten, Überschriften ohne Großbuchstaben.
- Keine Emojis mehr in der App. Quest-Symbole, Abzeichen und Avatare sind
  Linien-Icons oder der Anfangsbuchstabe.
- Home: Serie und heutiger Stand in einer Karte, Aktivität hinter der Glocke,
  eine Zeile pro Quest.
- Quest-Seite: Regeln, Verlauf, Einträge und Erinnerung als aufklappbare Zeilen.
- Freunde: leere Bereiche verschwinden, ein Menü pro Freund.
- Profil: neue Einstellungsseite hinter dem Zahnrad, Wochenrückblick im Profil.

## TestFlight „Was testen“ (von Hand in App Store Connect eintragen)

DE:

```
1.0.7: neues, ruhigeres Design ohne Emojis. Bitte besonders testen: alle Tabs durchsehen, auf Home und auf der Quest-Seite einchecken, die Einstellungen hinter dem Zahnrad im Profil, dunkles Design und große Schrift.
```

EN:

```
1.0.7: a new, calmer design without emojis. Please test: all tabs, checking in on Home and on the quest page, the settings behind the gear on your profile, dark mode and large text.
```

## Was diese Fassung nicht enthält

- Questtage in Ortszeit (der Server rechnet weiter in UTC-Tagen).
- Einladungslink oder QR-Code.
- Offline-Speichern für Stoppuhr- und Fortschrittseinträge.

609 Tests (ohne Golden-Tests) und die Golden-Tests unter Windows waren auf
`main` grün. Auf einem Gerät ist diese Fassung noch nicht gelaufen.
