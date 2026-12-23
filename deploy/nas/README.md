# Aura Quest auf dem UGREEN NAS (NAS-BRA)

Push-Reparatur 16.09.2026: Der Datenbankversand verwendet intern
`http://functions:9000/push-fcm` mit `x-push-secret`. Die alte Adresse über
Kong lieferte HTTP 401. Öffentliche Gateway-Regeln bleiben unverändert.
Prüfung: `node scripts/nas-fix-push-route.mjs`.
Details: [Android-Push-Prüfung](../../docs/2026-09-16-android-push.md).

Audit-Ergänzung 07.09.2026: Die September-Migrationen einschließlich
`20260907200000` sind auf dem NAS angewendet. Der zuvor defekte Push-Reaper
läuft erfolgreich. Details und Prüfgrenzen: [Prüfbericht](../../docs/2026-09-07-code-review.md).
Die folgende Aufbauhistorie stammt vom 28.07.2026. Dieses Dokument beschreibt, wie er
tatsächlich aufgesetzt ist, nicht mehr wie er aufgesetzt werden soll.

| Sicht | Pfad |
|---|---|
| NAS-intern (Docker) | `/volume2/Datenbanken/AuraQuest` |
| Von Windows (SMB) | `\\NAS-BRA\Datenbanken\AuraQuest` |

NAS unter `192.168.178.123`, UGOS-Oberfläche auf Port 9999, Supabase-Gateway
auf Port 8000. SSH-Zugang als `denzel` mit dem Schlüssel `~/.ssh/auraquest_nas`.

---

## Die eine Regel, die man nicht brechen darf

Der Stack läuft **auf dem NAS** und bindet den **NAS-internen** Pfad ein. Ein
PostgreSQL-Datenverzeichnis über eine SMB-Freigabe (`\\NAS-BRA\...`, ein
gemapptes Laufwerk, Docker auf dem PC mit CIFS-Mount) führt zu Datenkorruption:
Postgres verlangt fsync-Garantien, File-Locking und atomares Rename, die
SMB/CIFS nicht zusichert.

In den Ordner **hineinschauen** ist in Ordnung. Hineinschreiben oder Dateien
verschieben, während der Stack läuft, nicht.

---

## Aufbau

Eine einzige Datei beschreibt den Stack:

```
/volume2/Datenbanken/AuraQuest/
├── docker-compose.yaml        ← der gesamte Stack (11 Dienste)
├── .env                       ← alle Geheimnisse, chmod 600
├── pgimage/Dockerfile         ← eigenes Postgres-Image, siehe unten
├── volumes/db/data            ← der eigentliche Datenbestand
├── backups/                   ← pg_dump-Abzüge
│   └── compose-original/      ← der frühere Zwei-Datei-Aufbau
└── docker-compose.*.yml       ← ungenutzte Varianten aus dem Supabase-Repo
```

`COMPOSE_FILE=docker-compose.yaml` in der `.env` legt fest, welche Datei gilt.
Ohne diese Zeile würde Compose eine `docker-compose.yml` bevorzugen — und im
Ordner liegen mehrere Varianten aus dem Supabase-Repo herum.

Ursprünglich bestand der Stack aus `docker-compose.yml` (Supabase im Original)
plus `docker-compose.override.yml` (unsere NAS-Anpassungen). Beide liegen zur
Nachvollziehbarkeit in `backups/compose-original/`. Die Override-Datei ist auch
hier im Projekt abgelegt — sie ist die beste Zusammenfassung dessen, was wir
gegenüber dem Supabase-Original geändert haben.

Zusammengeführt wurden sie, weil die UGOS-Docker-App pro Projekt nur **eine**
Konfigurationsdatei verwaltet. Mit zwei Dateien hätte ein Import über die
Oberfläche die Override-Datei übergangen — und damit die beiden folgenden
Anpassungen verloren, was die Datenbank sofort lahmlegt.

---

## Zwei UGOS-Besonderheiten, die abgefangen sind

**1. Die Rechteschicht `ugacl` auf `/volume2`.** Sie lässt nur echte
NAS-Benutzer zu. Der übliche Postgres-UID 999 bekommt dort nichts — nicht
einmal Zugriff auf sein eigenes Datenverzeichnis. Deshalb läuft die Datenbank
als `1000:10` (denzel) aus einem abgeleiteten Image:

```dockerfile
FROM supabase/postgres:17.6.1.136
RUN usermod -u 1000 postgres
```

Gebaut als `auraquest/postgres:17`. Kong läuft als root, weil es zusätzlich in
eigene Verzeichnisse im Image schreiben muss.

Der Ratschlag „`chown -R 999:999`" aus der Supabase-Dokumentation hilft hier
**nicht** — die Sperre liegt nicht an den Dateirechten.

**2. Ein Container fällt aus dem Namensschema.** Zehn Container heißen
`auraquest-*`, einer heißt `realtime-dev.supabase-realtime`. Das ist Absicht:
Realtime leitet aus dem Containernamen seinen Tenant ab, und `kong.yml` spricht
ihn so an. Umbenennen bricht den Push.

---

## Projekt-Gruppierung

Beide Stacks auf dem NAS tragen einen Compose-Projektnamen und bekommen dadurch
ein eigenes Netzwerk:

| Projekt | Container | Netzwerk | Ordner |
|---|---|---|---|
| `auraquest` | 11 | `auraquest_default` | `/volume2/Datenbanken/AuraQuest` |
| `inventar-app` | 5 | `inventar-app_default` | `/volume2/Datenbanken/Inventar App` |

Jeder Container trägt zusätzlich ein Etikett `org.auraquest.rolle` bzw.
`org.inventar.rolle`, das in einem Satz erklärt, wofür er da ist.

**Der Reiter „Projekt" in der UGOS-Docker-App führt eine eigene Liste.** Über
die Kommandozeile gestartete Stacks tauchen dort nicht auf, auch wenn die
Container-Liste den Projektnamen korrekt anzeigt. Um sie einzutragen: Docker-App
→ Projekt → Erstellen → als Speicherpfad den jeweiligen Ordner wählen. UGOS
erkennt die vorhandene Konfiguration und bietet an, sie zu übernehmen.

---

## Der Pooler ist abgeschaltet

`auraquest-pooler` (Supavisor) ist seit dem 23.12.2026 mit `docker stop`
gestoppt. App und Backup sprechen direkt mit der Datenbank und brauchen ihn
nicht. Er wäre nur für Programme nötig, die sich von außen über Port 5433 oder
6543 verbinden.

**Grund:** Er ist als einziger Container fest an `192.168.178.123:5433`
gebunden, weil `127.0.0.1:5433` auf dem NAS schon belegt ist. Beim Neustart des
NAS fehlt diese Adresse für ein paar Sekunden. Startet Docker genau dann, bleibt
der Pooler sehr wahrscheinlich deshalb ohne Netzwerk und bricht jede Minute mit
`hostname: Temporary failure in name resolution` ab. So geschehen am 07.11. und
am 09.12.2026. Die Fehlermeldung von Docker selbst war nicht lesbar, die
Zeitstempel passen.

Er bleibt auch nach einem Neustart des NAS aus. **Ein `docker compose up -d` für
den ganzen Stack startet ihn wieder.** Danach erneut stoppen:

```bash
docker stop auraquest-pooler
```

Wird er doch gebraucht, reicht `docker start` nicht, weil ihm das Netzwerk
fehlt. Im Stack-Ordner neu anlegen, am besten vorher mit einem freien Port ohne
feste Adresse, sonst kommt der Fehler wieder:

```bash
docker compose up -d --no-deps --force-recreate supavisor
```

---

## Migrationen einspielen

Es gibt **keine Buchführung** auf dem NAS — die Tabelle
`supabase_migrations.schema_migrations` existiert hier nicht. Migrationen werden
von Hand eingespielt, und welche schon drauf sind, steht nur in diesem Dokument
und in den Prüfberichten unter `docs/`. Wer eine Datei zweimal einspielt, muss
sich darauf verlassen, dass sie das aushält; die Migrationen im Projekt sind
deshalb durchgehend mit `if not exists` / `drop … if exists` / `create or
replace` geschrieben.

Immer in **einer** Transaktion, sonst bleibt bei einem Fehler in Zeile 300 die
Hälfte der Änderung liegen:

```bash
ssh -i ~/.ssh/auraquest_nas denzel@192.168.178.123 \
  "docker exec -i auraquest-db psql -v ON_ERROR_STOP=1 --single-transaction -U postgres -d postgres" \
  < supabase/migrations/<datei>.sql
```

`--single-transaction` zusammen mit `ON_ERROR_STOP=1` heißt: alles oder nichts.

**Vorher trocken testen.** Dieselbe Zeile mit einem erzwungenen Rollback
drumherum prüft die Migration gegen das echte Schema, ohne etwas zu verändern —
das findet Tippfehler, fehlende Spalten und falsche Signaturen, die ein Blick
auf die Datei nicht findet:

```bash
{ echo "begin;"; echo "set local lock_timeout='3s';"; \
  cat supabase/migrations/<datei>.sql; echo "rollback;"; } \
| ssh -i ~/.ssh/auraquest_nas denzel@192.168.178.123 \
  "docker exec -i auraquest-db psql -v ON_ERROR_STOP=1 -U postgres -d postgres"
```

**Danach den Schema-Zwischenspeicher auffrischen.** PostgREST (`auraquest-rest`)
hält das Schema im Speicher und sieht neue Spalten, Tabellen und Funktionen
sonst nicht — die App bekommt dann Fehler, obwohl die Datenbank in Ordnung ist:

```bash
ssh -i ~/.ssh/auraquest_nas denzel@192.168.178.123 \
  "docker exec -i auraquest-db psql -U postgres -d postgres -c \"notify pgrst, 'reload schema'\""
```

Dass es gegriffen hat, steht im Log: `docker logs --tail 20 auraquest-rest`
zeigt dann `Received a schema cache reload message on the "pgrst" channel`
gefolgt von `Schema cache loaded …`. Die Zeitstempel dort sind **UTC**, nicht
NAS-Ortszeit.

**Reihenfolge gegenüber einem App-Build.** Die Migration muss **vor** dem Build
drauf, nicht danach. Fragt eine neue App-Fassung eine Spalte ab, die auf dem NAS
fehlt, bricht die Abfrage komplett weg — bei einer Spalte in der Questliste also
die Questliste. Umgekehrt ist eine rein additive Migration für die bereits
veröffentlichte Fassung harmlos: sie liest die neue Spalte nicht.

Wird dabei eine RPC-Signatur erweitert, muss die alte Fassung **weg**
(`drop function if exists …` mit der alten Argumentliste). Zwei Überladungen mit
Vorgabewerten machen den Aufruf mehrdeutig, und PostgREST kann ihn dann nicht
mehr auflösen — auch nicht für die alte App. Zur Gegenprobe:

```sql
select proname, pg_get_function_arguments(oid) from pg_proc p
 join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and proname = '<name>';
```

**Rollback-Punkt vorher anlegen** — das ist der Grund, warum es die
`vor-*.dump`-Dateien gibt, die die Rotation absichtlich nicht anfasst:

```bash
ssh -i ~/.ssh/auraquest_nas denzel@192.168.178.123 \
  "docker exec auraquest-backup sh -c 'umask 077; pg_dump -Fc > /backups/vor-<thema>-<datum>.dump'"
```

Angewendet am 02.11.2026: `20261102120000_clock_quests.sql` (CLOCK-Quests —
Spalte `challenges.tracking`, Tabelle `clock_sessions`, RPCs `clock_start` /
`clock_stop` / `clock_discard`, `create_challenge` um `p_tracking` erweitert).
Rollback-Punkt: `vor-clock-quests-20261102.dump`. Nachgeprüft: Spalte mit
Vorgabe `'manual'`, RLS aktiv, der partielle Unique-Index
`clock_sessions_one_open` vorhanden, `create_challenge` genau **einmal**
definiert, 21 bestehende Quests unverändert auf `manual`.

Angewendet am 11.11.2026: `20261110120000_clock_rest_days.sql` (`clock_start`
lehnt an Ruhetagen der Quest ab). Rollback-Punkt:
`vor-clock-rest-days-20261111.dump`. Vorher trocken getestet. Nachgeprüft:
`clock_start` genau **einmal** definiert, enthält die `isodow`-Prüfung,
`authenticated` darf sie ausführen; PostgREST-Schema neu geladen.

Angewendet am 23.12.2026, in dieser Reihenfolge:
`20261223120000_join_codes_and_friend_league.sql` (Beitritt per Code,
Wochenliga; rein additiv) und `20261223130000_leave_and_hide_when_out.sql`
(ersetzt `leave_challenge` und `hide_trophy`: Ausgeschiedene können eine
laufende Last-Man-Standing-Quest aus ihrer Liste nehmen). Mit älteren
App-Versionen verträglich. Rollback-Punkt:
`vor-join-codes-league-20261223.dump`. Nachgeprüft: `quest_join_codes` mit RLS
und ohne Leserecht für `authenticated`; die sechs RPCs darf `authenticated`
ausführen, `anon` nicht, die drei Hilfsfunktionen keiner von beiden; Anzahl der
Quests, Teilnehmer, Einladungen und XP-Ereignisse unverändert; PostgREST-Schema
neu geladen.

---

## Backups

Läuft automatisch. Der Container **`auraquest-backup`** legt täglich um **03:15**
einen Abzug in `backups/` ab und behält die **14 jüngsten**. Das Skript dazu ist
[`backup-loop.sh`](backup-loop.sh); es wird schreibgeschützt in den Container
eingehängt.

Die Rotation fasst ausschließlich das Muster `auraquest-*.dump` an. Von Hand
angelegte Sicherungen (`…-before-*.dump`, `vor-*.dump`) bleiben absichtlich
liegen — sie sind Rollback-Punkte vor riskanten Migrationen und sollen nicht
wegrotiert werden. Dafür wachsen sie unbegrenzt und brauchen gelegentlich
einen Blick von Hand; am 26.10.2026 wurden zehn reine Wiederholungsabzüge
entfernt (je Traube blieb der jüngste), das verbleibende Verzeichnis liegt
bei 90 MB.

Seit dem Audit vom 07.09.2026 werden Dumps mit `umask 077` geschrieben und
dem NAS-Besitzer `1000:10` zugeordnet (über `BACKUP_UID`/`BACKUP_GID`
überschreibbar). Projekt- und Backup-Verzeichnis sind 700, `.env`, Compose-Datei
und Dumps 600. Die Backup-Routine wurde danach mit einem echten Dump geprüft.

Ein Dateikopie-Backup einer **laufenden** Datenbank ist nicht garantiert
wiederherstellbar — mittendrin geschriebene Seiten ergeben eine Datenbank, die
vielleicht startet und vielleicht nicht. `pg_dump` liest dagegen einen
konsistenten Schnappschuss.

**Warum ein Container und kein Cron-Eintrag:** Die Benutzer-Crontab auf dem NAS
ist nicht beschreibbar (`/var/spool/cron: Permission denied`). Die Alternativen
bräuchten entweder `sudo` oder den Docker-Socket — letzterer ist auf einem
öffentlich erreichbaren Rechner faktisch ein Root-Zugang. Der Container spricht
Postgres nur über das Netz an und kann sonst nichts.

Jeder Abzug wird direkt nach dem Schreiben mit `pg_restore -l` geprüft; eine
Datei mit weniger als 50 Einträgen gilt als unvollständig und wird verworfen,
damit eine abgebrochene Sicherung keine gute überschreibt.

Nachsehen:

```bash
docker logs auraquest-backup | tail -20
ls -lht /volume2/Datenbanken/AuraQuest/backups/*.dump | head
```

**Nicht auf dem NAS-Host prüfen.** Der Host bringt die PostgreSQL-**15**-
Clients mit (`/usr/bin/pg_restore`), die Abzüge schreibt der Container mit
PostgreSQL **17**. Ein `pg_restore` auf dem Host scheitert deshalb mit
`unsupported version (1.16) in file header`. Das ist **kein** Defekt der
Sicherung — nur ein zu alter Client. Im Ernstfall führt diese Meldung sonst
zu dem Schluss, die Datensicherung sei unbrauchbar. Immer im Container
nachsehen:

```bash
docker exec auraquest-backup sh -c \
  'pg_restore -l /backups/auraquest-20261026-0315.dump | grep -c "^[0-9]"'
```

Geprüft am 26.10.2026: die drei jüngsten Abzüge liefern je 1175 Einträge.

---

## Wiederherstellung

**Getestet am 06.08.2026:** Abzug in eine leere Datenbank zurückgespielt, alle
Zeilenzahlen stimmten überein — 6 Konten, 7 Quests, 27 Check-ins, und die Summe
aller Aura-Stände exakt gleich (12325).

### In einen isolierten Wiederherstellungscontainer

Am 07.09.2026 wurde das Tagesbackup mit Besitzern und ACLs fehlerfrei in
einen separaten PostgreSQL-17-Container eingespielt. `pg_cron` war dort mit
`cron.launch_active_jobs=off` angehalten und das Netzwerk deaktiviert.
Die Supabase-Basisrollen müssen vorhanden sein; im Testimage fehlten
`supabase_realtime_admin` und `supabase_functions_admin` und wurden vorab
angelegt. Restore und Rollenänderungen ausschließlich am neuen Testcontainer
durchführen. Den geprüften Dump zuerst als `/tmp/nas.dump` hineinkopieren.

```bash
docker exec aura100-nas-restore pg_restore -U postgres -d postgres \
  --clean --if-exists --exit-on-error /tmp/nas.dump
```

`--no-privileges` eignet sich nicht als unverifizierte Produktions-Restore-
Anleitung: damit fehlen die wiederherzustellenden Zugriffssperren und Grants.
Besitzer, RLS, Spaltenrechte und RPC-Rechte vor einer Freigabe explizit prüfen.

### Fehler bei abweichenden Zielumgebungen

Beim Zurückspielen in eine **andere** Datenbank als `postgres` erscheinen acht
Fehler. Diese dürfen nicht pauschal ignoriert werden: auch fehlende
Infrastruktur und Berechtigungen verhindern einen vollständigen Restore.

| Meldung | Grund |
|---|---|
| `can only create extension in database postgres` | `pg_cron` lässt sich nur in der Datenbank `postgres` anlegen |
| `extension "pg_cron" does not exist` | Folge davon |
| `schema "cron" does not exist` (2×) | Folge davon |
| `permission denied to set parameter log_min_messages` | Realtime-Funktion, braucht Superuser |
| `permission denied for table secrets` | Vault-Tabelle |

### Danach unbedingt prüfen

Die **Cron-Jobs** kommen bei einem Restore in eine andere Datenbank **nicht**
mit. An ihnen hängt die gesamte Spiel-Ökonomie:

```sql
select jobname, schedule, command from cron.job;
```

Erwartet werden sechs Einträge: `aura-settlement` (`5 * * * *`), `duel-expiry`
(`10 * * * *`), `deliver-notifications` (`* * * * *`), `reap-push-failures`
(`*/5 * * * *`), `send-quest-reminders` (`*/5 * * * *`) und
`prune-notification-outbox` (`30 4 * * *`). Fehlen sie,
müssen sie mit `cron.schedule(...)` neu angelegt werden — sonst laufen Strafen,
Strikes und Quest-Abschlüsse stillschweigend nicht mehr.

---

## Erreichbarkeit von außen — Cloudflare Tunnel

Die öffentliche Adresse ist **`https://api.brenzel.uk`**. Am Router ist **kein
Port freigegeben**: der Container `auraquest-tunnel` (Image
`cloudflare/cloudflared`) baut die Verbindung von innen nach außen auf und
Cloudflare reicht Anfragen darüber zurück. Das funktioniert deshalb auch hinter
CGNAT, verbirgt die Heim-IP und bringt das TLS-Zertifikat mit.

Die Weiterleitung selbst (`api.brenzel.uk` → `http://auraquest-gateway:8000`)
steht **nicht** in diesem Repo, sondern in der Cloudflare-Oberfläche unter
Zero Trust → Networks → Tunnels → Public Hostname. Der Container kennt nur
`CLOUDFLARED_TOKEN` aus der `.env` und holt sich den Rest von dort.

Drei Werte in der `.env` müssen zur Domain passen, sonst baut GoTrue falsche
Links in Bestätigungs-Mails und OAuth-Rückläufe:

```
SUPABASE_PUBLIC_URL=https://api.brenzel.uk
API_EXTERNAL_URL=https://api.brenzel.uk
SITE_URL=https://api.brenzel.uk
```

Läuft der Tunnel?

```bash
docker logs auraquest-tunnel 2>&1 | grep "Registered tunnel connection"
# vier Verbindungen zu zwei Rechenzentren = normal (Redundanz)
```

---

## Prüfen, ob alles läuft

```bash
docker compose ps                                    # 11× healthy, der Pooler fehlt (abgeschaltet)
curl -s -o /dev/null -w "%{http_code}\n" -H "apikey: $ANON_KEY" \
  "https://api.brenzel.uk/rest/v1/profiles?select=id&limit=1"
```

Antwortet die Domain nicht, grenzt der direkte Weg im LAN ein, ob es am Tunnel
oder am Stack liegt:

```bash
curl -s -o /dev/null -w "%{http_code}\n" -H "apikey: $ANON_KEY" \
  "http://192.168.178.123:8000/rest/v1/profiles?select=id&limit=1"
```

Erwartet: HTTP 200. Der Wurzelpfad `/rest/v1/` liefert dagegen absichtlich 403
(„You cannot consume this service") — das ist kein Fehler, den Pfad gibt Kong
nur an `service_role` frei.

Die Cron-Jobs, an denen die gesamte Spiel-Ökonomie hängt:

```sql
select jobid, schedule, command from cron.job;
--  1 | 5 * * * *  | select public.settle_periods()
--  2 | 10 * * * * | select public.expire_duels()
```
