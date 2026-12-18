# Einrichtung

Alles läuft im Terminal des VPS (hPanel → VPS → Browser-Terminal) als `root`.
**Passwörter nur dort eingeben, nie im Chat, im Repo oder im Codespace.**

Voraussetzung: Der DNS-Eintrag `office` (Typ `A`, Ziel: IP des VPS) ist gesetzt und
dieser Stand ist in `main`.

## Teil 1: Mails

### 1. Lesezugriff aufs Repo
```bash
ssh-keygen -t ed25519 -N "" -f /root/.ssh/claude_office -C vps-claude-office
cat /root/.ssh/claude_office.pub
```
Die ausgegebene Zeile bei GitHub eintragen: Repo → Settings → Deploy keys →
Add deploy key. „Allow write access“ **nicht** ankreuzen.

### 2. Installieren
```bash
git clone -c core.sshCommand="ssh -i /root/.ssh/claude_office -o IdentitiesOnly=yes" \
  ssh://git@github.com/gerf187/claude_office.git /opt/projects/office
cd /opt/projects/office
./setup.sh
```
Am Ende muss `OK: Ohne Schluessel kein Zutritt (401).` stehen. Sonst stoppt das
Skript den Zugang selbst.

### 3. Erstes Postfach
```bash
./setup.sh konto energieberatung
```
Gefragt ist das Passwort des Postfachs, nicht das von hPanel. Vertippt? Befehl einfach
wiederholen.

### 4. In Claude eintragen
`./setup.sh schluessel` zeigt den Schlüssel. In Claude → Connectors → eigenen Connector
(Web) hinzufügen:

- Name: `Claude Office Mail`
- URL: `https://office.esser-energieberatung.de/mcp`
- Anmeldung: API-Schlüssel oder Request-Header
- Header `Authorization`, Wert: die komplette Ausgabe, beginnend mit `Bearer`

Danach in den Werkzeug-Rechten des Connectors `send_email` und `forward_email` auf
„immer fragen“ stellen. Das ist die zweite Sicherung
für „Senden nur nach Freigabe“.

### 5. Weitere Postfächer
| Befehl | Vorher nötig |
|---|---|
| `./setup.sh konto privat` | Gmail: 2-Faktor an, App-Passwort: https://myaccount.google.com/apppasswords |
| `./setup.sh konto immobilien` | wie oben, im anderen Google-Konto |
| `./setup.sh konto gmx` | GMX: POP3/IMAP-Zugriff erlauben, bei 2-Faktor eigenes App-Passwort |

## Teil 2: sevDesk
Token in sevDesk kopieren: Einstellungen → Benutzer → eigener Benutzer → API-Token.
Er kann alles, was der eigene Zugang kann. Also behandeln wie ein Passwort.

```bash
./setup.sh sevdesk
```

In Claude einen zweiten Connector anlegen: Name `Claude Office sevDesk`, URL
`https://office.esser-energieberatung.de/sevdesk`, Header und Schlüssel wie bei den Mails.
Alle Werkzeuge, die etwas ändern (`create_…`, `update_…`, `book_…`, `mark_…`, `reset_…`,
`tag_…`, `send_…`, `cancel_…`, `enshrine_…`, `sevdesk_api_request`), auf „immer fragen“
stellen. Wichtig, denn freigeschaltet ist der volle Umfang der sevDesk-Schnittstelle,
auch Versenden, Stornieren, Festschreiben und Löschen.

Neue Dokumente sind Entwürfe. Senden, Buchen, Stornieren und Löschen zeigen zuerst eine
Vorschau und laufen erst nach einer Bestätigung.

## Teil 3: OneDrive-Brücke
Holt jede Minute Kopien aus `Claude Office/Versand` (Anhänge) und aus
`ARBEIT/Energieberatung Esser/Belege für Sev Desk` (Belege). Sie bekommt nur Leserechte.

Damit sich der Browser am PC anmelden kann, am PC in der Eingabeaufforderung:
```
ssh -L 53682:localhost:53682 root@IP-DES-VPS
```
In diesem Fenster:
```bash
cd /opt/projects/office
docker run --rm -it --network host -v "$PWD/rclone:/r" -e RCLONE_CONFIG=/r/rclone.conf \
  rclone/rclone:1.71.0 config
```
- `n` (neu), Name `onedrive`, Typ `onedrive`, client_id und secret leer, Region `global`
- Advanced config: `y`. Bei `access_scopes` die Auswahl **Read only**, sonst Enter
- Auto config: `y`. Den angezeigten Link `http://127.0.0.1:53682/…` am PC öffnen, anmelden
- `OneDrive Personal or Business` wählen, bestätigen, mit `q` beenden

```bash
./setup.sh onedrive
docker compose logs --tail 20 onedrive
```

## Notfall
- Alles sofort sperren: `docker compose down`
- Schlüssel tauschen: `rm .env && ./setup.sh`, dann den neuen Schlüssel in Claude eintragen
- Postfach sperren: `./setup.sh sperren <name>`
