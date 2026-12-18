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

## Teil 2: Anhänge aus OneDrive
Die Brücke holt jede Minute Kopien aus `Claude Office/Versand`. Sie bekommt nur
Leserechte und kann in OneDrive nichts ändern oder löschen.

```bash
docker compose run --rm -it --entrypoint rclone onedrive config
```
- `n` (neu), Name `onedrive`, Typ `onedrive`, client_id und secret leer lassen
- Region `global`
- Advanced config: `y`. Bei `access_scopes` die Auswahl **Read only** nehmen, sonst Enter
- Auto config: `n`. Den angezeigten Befehl `rclone authorize …` am eigenen PC ausführen
  (rclone gibt es auf https://rclone.org/downloads/), anmelden, Ergebnis zurückkopieren
- `OneDrive Personal or Business` wählen und bestätigen

```bash
docker compose --profile onedrive up -d
docker compose logs --tail 20 onedrive
```

## Notfall
- Alles sofort sperren: `docker compose --profile onedrive down`
- Schlüssel tauschen: `rm .env && ./setup.sh`, dann den neuen Schlüssel in Claude eintragen
- Postfach sperren: `./setup.sh sperren <name>`
