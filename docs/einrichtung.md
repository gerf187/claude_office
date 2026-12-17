# Einrichtung

Alle Befehle laufen im Terminal des VPS (hPanel → VPS → Browser-Terminal) als `root`.
**Passwörter nur dort eingeben, nie im Chat, im Repo oder im Codespace.**

`ADRESSE` und `NAME` sind Platzhalter: durch die eigene Mailadresse und den eigenen
Namen ersetzen.

## 1. DNS-Eintrag
In der Zone `esser-energieberatung.de`: Typ `A`, Name `office`, Ziel ist die IP des VPS.
Alle anderen Einträge bleiben, wie sie sind.

## 2. Repo auf den VPS holen
Der VPS bekommt einen Schlüssel, der nur dieses Repo lesen darf:

```bash
ssh-keygen -t ed25519 -N "" -f /root/.ssh/claude_office -C vps-claude-office
cat /root/.ssh/claude_office.pub
```

Die ausgegebene Zeile bei GitHub eintragen: Repo → Settings → Deploy keys →
Add deploy key. „Allow write access“ **nicht** ankreuzen. Dann:

```bash
export GIT_SSH_COMMAND="ssh -i /root/.ssh/claude_office -o IdentitiesOnly=yes"
git clone ssh://git@github.com/gerf187/claude_office.git /opt/projects/office
cd /opt/projects/office
git config core.sshCommand "$GIT_SSH_COMMAND"
```

## 3. Schlüssel für Claude erzeugen

```bash
cp .env.example .env && chmod 600 .env
sed -i "s/^OFFICE_TOKEN=.*/OFFICE_TOKEN=$(openssl rand -hex 32)/" .env
install -d -m 700 -o 1000 -g 1000 data
```

## 4. Mail-Server vorbereiten

```bash
docker compose run --rm cli config init --database /config/managed.sqlite3
docker compose run --rm cli config update-policy --expected-revision 1 \
  --allowed-mutations 'draft,organize' \
  --allowed-recipients '*' \
  --enable-attachment-content
```

Erlaubt sind damit: lesen, sortieren, Ordner anlegen, Entwürfe ablegen, Anhänge lesen.
Gesperrt sind: senden und löschen. `'*'` erlaubt Entwürfe an beliebige Empfänger.

## 5. Erstes Konto: Energieberatung

```bash
docker compose run --rm cli account add energieberatung \
  --email ADRESSE --full-name "NAME" --imap-host imap.hostinger.com
docker compose run --rm cli account test energieberatung incoming
```

Das Passwort wird abgefragt. Es ist das Passwort des Postfachs, nicht das von hPanel.
Es wird kein Postausgang (SMTP) hinterlegt. Der Server kann also gar nicht senden.

## 6. Starten und Schutz prüfen

```bash
docker compose up -d
docker compose ps
curl -s -o /dev/null -w '%{http_code}\n' https://office.esser-energieberatung.de/mcp
```

Ergebnis muss **401** sein (ohne Schlüssel kein Zutritt). Bei jedem anderen Ergebnis
`docker compose down` ausführen und erst den Fehler klären.

## 7. In Claude eintragen
Claude → Connectors → eigenen Connector (Web) hinzufügen:

- Name: `Claude Office Mail`
- URL: `https://office.esser-energieberatung.de/mcp`
- Anmeldung: API-Schlüssel oder Request-Header
- Header `Authorization`, Wert `Bearer <Schlüssel>`

Den Schlüssel zeigt `grep OFFICE_TOKEN .env`. Nur in dieses Feld kopieren.

## 8. Weitere Konten (erst nach erfolgreichem Test)

**Gmail (beide):** 2-Faktor einschalten, dann ein App-Passwort erstellen:
https://myaccount.google.com/apppasswords

```bash
docker compose run --rm cli account add privat \
  --email ADRESSE --full-name "NAME" --imap-host imap.gmail.com
docker compose run --rm cli account add immobilien \
  --email ADRESSE --full-name "NAME" --imap-host imap.gmail.com
```

**GMX:** In den Einstellungen unter „POP3/IMAP Abruf“ den Zugriff erlauben. Bei aktiver
2-Faktor-Anmeldung ein anwendungsspezifisches Passwort erstellen.

```bash
docker compose run --rm cli account add gmx \
  --email ADRESSE --full-name "NAME" --imap-host imap.gmx.net
```

Jedes Konto prüfen: `docker compose run --rm cli account test <name> incoming`

## Notfall
- Zugang sofort sperren: `docker compose down`
- Schlüssel tauschen: `sed`-Befehl aus Schritt 3, dann `docker compose up -d`,
  danach den neuen Schlüssel in Claude eintragen
- Einzelnes Konto sperren: `docker compose run --rm cli account disable <name>`
