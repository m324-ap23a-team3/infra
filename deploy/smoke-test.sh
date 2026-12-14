#!/usr/bin/env bash
# Smoke Test nach jedem Deployment (infra#6), für temp-01 und aws-01.
# Abgeleitet aus den Abnahmekriterien:
#   US1 (ms1#4)  POST /api/mitarbeiter: 201 mit ID, 400 mit Meldung pro Feld
#   US2 (ms1#6)  GET  /api/mitarbeiter: Liste enthält den neuen Mitarbeiter
#   US3 (ms2#4)  POST /api/tickets: 201 mit gültigem Mitarbeiter aus MS1, 400 bei unbekanntem
#                Mitarbeiter (echter Aufruf MS2 -> MS1) und bei unbekanntem Status
#
#   ./deploy/smoke-test.sh http://localhost        # Basis-URL vor /ms1 und /ms2
#
# Legt pro Lauf einen Mitarbeiter (Nachname «Smoke Test») und ein Ticket an. Exit 1, wenn eine Prüfung
# fehlschlägt. Braucht nur bash und curl (läuft auch per «ssh host bash -s -- URL < smoke-test.sh»).
set -uo pipefail

basis=${1:?Basis-URL fehlt, z. B. http://localhost}
basis=${basis%/}
fehler=0
status=""
antwort=""

# anfrage METHODE PFAD [JSON]: setzt status und antwort
anfrage() {
  local datei
  datei=$(mktemp)
  if [ $# -ge 3 ]; then
    status=$(curl -sS -m 15 -o "$datei" -w '%{http_code}' -X "$1" "$basis$2" \
      -H 'Content-Type: application/json' --data "$3" 2>/dev/null) || status=000
  else
    status=$(curl -sS -m 15 -o "$datei" -w '%{http_code}' -X "$1" "$basis$2" 2>/dev/null) || status=000
  fi
  antwort=$(cat "$datei")
  rm -f "$datei"
}

# pruefe NAME ERWARTETER_STATUS [TEXT_IM_BODY]
pruefe() {
  if [ "$status" = "$2" ] && { [ $# -lt 3 ] || [[ "$antwort" == *"$3"* ]]; }; then
    echo "OK    $1 ($status)"
  else
    echo "FEHLER $1: erwartet $2${3:+ mit «$3»}, erhalten $status"
    echo "       ${antwort:0:300}"
    fehler=1
  fi
}

echo "Smoke Test gegen $basis"

# Erreichbarkeit: Die Dienste dürfen nach dem Deployment kurz brauchen
for app in ms1 ms2; do
  for _ in $(seq 30); do
    anfrage GET "/$app/health"
    [ "$status" = 200 ] && break
    sleep 2
  done
  pruefe "$app /health" 200 '"ok"'
done

# US1: Mitarbeiter erfassen
heute=$(date -u +%d.%m.%Y)
anfrage POST /ms1/api/mitarbeiter \
  "{\"vorname\":\"Deploy\",\"nachname\":\"Smoke Test\",\"beitrittsdatum\":\"$heute\",\"skilllevel\":3}"
pruefe "US1 Mitarbeiter erfassen" 201 '"nachname":"Smoke Test"'
id=$(printf '%s' "$antwort" | sed -n 's/.*"id":\([0-9][0-9]*\).*/\1/p')

anfrage POST /ms1/api/mitarbeiter '{"vorname":"","nachname":"Smoke Test","beitrittsdatum":"01.01.2020","skilllevel":6}'
pruefe "US1 ungültiger Mitarbeiter (Skilllevel 6)" 400 '"skilllevel"'

if [ -z "$id" ]; then
  echo "FEHLER Keine Mitarbeiter-ID aus US1, die Prüfungen für US2 und US3 entfallen"
  exit 1
fi

# US2: Mitarbeiter auslesen
anfrage GET /ms1/api/mitarbeiter
pruefe "US2 Liste enthält Mitarbeiter $id" 200 "\"id\":$id,"

# US3: Ticket erfassen, MS2 prüft den Mitarbeiter bei MS1
anfrage POST /ms2/api/tickets \
  "{\"status\":\"Open\",\"titel\":\"Smoke Test\",\"beschreibung\":\"Deployment-Check\",\"mitarbeiterId\":$id}"
pruefe "US3 Ticket mit Mitarbeiter $id" 201 "\"mitarbeiterId\":$id"

anfrage POST /ms2/api/tickets '{"status":"Open","titel":"Smoke Test","mitarbeiterId":999999999}'
pruefe "US3 unbekannter Mitarbeiter" 400 '"mitarbeiterId"'

anfrage POST /ms2/api/tickets "{\"status\":\"Erledigt\",\"titel\":\"Smoke Test\",\"mitarbeiterId\":$id}"
pruefe "US3 unbekannter Status" 400 '"status"'

if [ "$fehler" -ne 0 ]; then
  echo "Smoke Test fehlgeschlagen"
  exit 1
fi
echo "Smoke Test bestanden"
