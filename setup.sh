#!/usr/bin/env bash
# Richtet Claude Office auf dem VPS ein.
#   ./setup.sh               Grundeinrichtung, kann gefahrlos wiederholt werden
#   ./setup.sh konto NAME    Postfach anbinden: energieberatung|privat|immobilien|gmx
#   ./setup.sh sevdesk       sevDesk anbinden (fragt nach dem API-Token)
#   ./setup.sh onedrive      OneDrive-Bruecke starten (nach der Anmeldung)
#   ./setup.sh sperren NAME  Postfach sperren
#   ./setup.sh schluessel    Schluessel fuer Claude anzeigen
set -euo pipefail
cd "$(dirname "$0")"

cli() { docker compose run --rm -T cli "$@"; }
fehler() { echo "FEHLER: $*" >&2; exit 1; }

grundeinrichtung() {
  [ "$(id -u)" = 0 ] || fehler "bitte als root ausfuehren"
  if [ ! -f .env ]; then
    (umask 077; sed "s/^OFFICE_TOKEN=.*/OFFICE_TOKEN=$(openssl rand -hex 32)/" .env.example > .env)
    echo "Schluessel erzeugt."
  fi
  install -d -m 700 -o 1000 -g 1000 data versand belege rclone
  if [ ! -f data/managed.sqlite3 ]; then
    cli config init --database /config/managed.sqlite3 </dev/null
  fi
  local rev
  rev=$(cli config policy --json </dev/null | grep -o '"revision":[0-9]*' | head -1 | cut -d: -f2)
  [ -n "$rev" ] || fehler "Einstellungen des Mail-Servers nicht lesbar"
  # Kein "delete": Loeschen bleibt gesperrt.
  cli config update-policy --expected-revision "$rev" \
    --allowed-mutations 'draft,organize,send' --allowed-recipients '*' \
    --enable-attachment-content </dev/null
  docker compose up -d
  pruefen
}

pruefen() {
  local domain code i
  domain=$(grep '^OFFICE_DOMAIN=' .env | cut -d= -f2)
  echo "Pruefe den Zugangsschutz von https://$domain ..."
  for i in $(seq 1 12); do
    code=$(curl -s -o /dev/null -m 10 -w '%{http_code}' "https://$domain/mcp" || true)
    if [ "$code" = 401 ]; then
      echo "OK: Ohne Schluessel kein Zutritt (401)."
      return
    fi
    sleep 5
  done
  docker compose stop tuersteher
  fehler "erwartet 401, bekommen $code. Zugang wurde vorsichtshalber gestoppt."
}

revision() {
  cli account show "$1" --json </dev/null | grep -o '"revision":[0-9]*' | head -1 | cut -d: -f2
}

sperren() {
  cli account disable "$1" --expected-revision "$(revision "$1")" </dev/null
}

konto() {
  local name=$1 imap smtp sent=--save-to-sent adresse passwort
  case "$name" in
    energieberatung) imap=imap.hostinger.com; smtp=smtp.hostinger.com ;;
    # Gmail legt Gesendetes selbst ab, sonst laege jede Mail doppelt dort.
    privat|immobilien) imap=imap.gmail.com; smtp=smtp.gmail.com; sent=--no-save-to-sent ;;
    gmx) imap=imap.gmx.net; smtp=mail.gmx.net ;;
    *) fehler "unbekanntes Konto '$name'" ;;
  esac
  read -rp "Mailadresse fuer $name: " adresse
  read -rsp "Passwort (wird nicht angezeigt): " passwort; echo
  [ -n "$adresse" ] && [ -n "$passwort" ] || fehler "Adresse oder Passwort leer"
  if cli account show "$name" --json </dev/null >/dev/null 2>&1; then
    # Schon vorhanden (z. B. vertippt): Adresse und Passwort ersetzen.
    local rolle
    cli account update "$name" --expected-revision "$(revision "$name")" --email "$adresse" \
      --imap-user "$adresse" --smtp-user "$adresse" </dev/null
    for rolle in incoming outgoing; do
      printf '%s\n' "$passwort" | cli account set-secret "$name" "$rolle" --password-stdin
    done
  else
    # Einmal fuer den Posteingang, einmal fuer den Postausgang.
    printf '%s\n%s\n' "$passwort" "$passwort" | cli account add "$name" \
      --email "$adresse" --full-name "${OFFICE_NAME:-Björn Esser}" \
      --imap-host "$imap" --smtp-host "$smtp" --smtp-port 465 "$sent" --password-stdin
  fi
  unset passwort
  cli account test "$name" incoming </dev/null
  cli account test "$name" outgoing </dev/null
  echo "OK: $name ist angebunden."
}

# Merkt sich den Baustein, damit er auch nach "docker compose up -d" laeuft.
baustein() {
  local liste
  liste=$(sed -n 's/^COMPOSE_PROFILES=//p' .env)
  case ",$liste," in
    *",$1,"*) return ;;
  esac
  sed -i '/^COMPOSE_PROFILES=/d' .env
  echo "COMPOSE_PROFILES=${liste:+$liste,}$1" >> .env
}

sevdesk() {
  local token
  [ -f .env ] || fehler "zuerst ./setup.sh ausfuehren"
  read -rsp "sevDesk API-Token (wird nicht angezeigt): " token; echo
  [[ "$token" =~ ^[A-Za-z0-9]{20,}$ ]] || fehler "das sieht nicht nach einem API-Token aus"
  (umask 077; printf 'SEVDESK_API_TOKEN=%s\n' "$token" > sevdesk.env)
  baustein sevdesk
  docker compose up -d --build --force-recreate sevdesk
  echo "OK: sevDesk ist gestartet."
}

onedrive() {
  [ -s rclone/rclone.conf ] || fehler "zuerst bei OneDrive anmelden, siehe docs/einrichtung.md"
  chown -R 1000:1000 rclone
  baustein onedrive
  docker compose up -d onedrive
  echo "OK: OneDrive-Bruecke ist gestartet."
}

case "${1:-}" in
  "") grundeinrichtung ;;
  konto) konto "${2:-}" ;;
  sevdesk) sevdesk ;;
  onedrive) onedrive ;;
  sperren) sperren "${2:?Kontoname fehlt}" ;;
  schluessel) echo "Bearer $(grep '^OFFICE_TOKEN=' .env | cut -d= -f2)" ;;
  *) fehler "unbekannter Befehl '$1'" ;;
esac
