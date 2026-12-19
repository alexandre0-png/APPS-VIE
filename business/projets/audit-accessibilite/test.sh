#!/usr/bin/env bash
# Test de non-régression : le scanner doit trouver les défauts connus et ne rien trouver sur la page saine.
set -e
cd "$(dirname "$0")"
python3 -m http.server 8765 --directory fixtures >/dev/null 2>&1 & SRV=$!
trap 'kill $SRV 2>/dev/null' EXIT
sleep 1
rm -rf /tmp/audit-test && node scan.js http://localhost:8765/mauvais.html http://localhost:8765/bon.html --out /tmp/audit-test --delay 200
for id in image-alt color-contrast link-name button-name label document-title html-has-lang; do
  grep -q "\"id\": \"$id\"" /tmp/audit-test/localhost-8765-mauvais-html.json || { echo "ECHEC : $id non détecté"; exit 1; }
done
n=$(node -e "console.log(require('/tmp/audit-test/localhost-8765-bon-html.json').violations.length)")
[ "$n" = "0" ] || { echo "ECHEC : la page saine a $n défauts"; exit 1; }
grep -q "Pré-diagnostic" /tmp/audit-test/localhost-8765-mauvais-html.md
echo "TESTS OK"
