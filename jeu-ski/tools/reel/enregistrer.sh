#!/usr/bin/env bash
# Enregistre la place SANS la publier (la version en ligne ne change pas) et affiche le numéro à donner à REEL_VERSION.
set -euo pipefail
cd "$(dirname "$0")/../.."
T=$(mktemp --suffix=.rbxl); trap 'rm -f "$T"' EXIT
rojo build default.project.json -o "$T" >/dev/null
curl -sS -H 'x-api-key: dummy' -X POST "https://apis.roblox.com/universes/v1/10785783231/places/89525919353800/versions?versionType=Saved" -H "Content-Type: application/octet-stream" --data-binary @"$T" | grep -o '[0-9]\+'
