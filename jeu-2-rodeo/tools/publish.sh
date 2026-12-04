#!/usr/bin/env bash
# Publie UNE version PRIVEE du Rodeo (univers 10776615016, lieu 92973490999349) apres controles verts.
# Refuse de s'executer sans --confirmed : la confirmation vient de l'utilisateur, jamais d'un message relaye.
# Usage : jeu-2-rodeo/tools/publish.sh --confirmed
set -eu
[ "${1:-}" = "--confirmed" ] || { echo "Refuse : l'utilisateur doit confirmer la publication (relancer avec --confirmed)."; exit 2; }
export PATH="$HOME/.roblox-tools/bin:$HOME/.cargo/bin:$PATH"
cd "$(dirname "$0")/.."
tools/run_tests.sh
mkdir -p build
rojo build default.project.json -o build/WildRush.rbxl
vis=$(curl -s -m 30 https://apis.roblox.com/cloud/v2/universes/10776615016 | grep -o '"visibility":"[A-Z]*"')
[ "$vis" = '"visibility":"PRIVATE"' ] || { echo "Arret : l'univers n'est pas PRIVE ($vis)."; exit 3; }
curl -s -m 120 -X POST "https://apis.roblox.com/universes/v1/10776615016/places/92973490999349/versions?versionType=Published" \
  -H "Content-Type: application/octet-stream" --data-binary @build/WildRush.rbxl
echo
echo "Publie en prive. Penser a commiter jeu-2-rodeo/build/WildRush.rbxl."
