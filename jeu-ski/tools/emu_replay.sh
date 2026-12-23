#!/usr/bin/env bash
# Rejoue le scénario émulé sur une AUTRE révision du jeu (preuve « échoue avant, passe après »).
# Usage : bash tools/emu_replay.sh <révision git> [options de tools/run_emu.luau]
# Exemple : bash tools/emu_replay.sh 60c36ff^   (révision du premier test Studio : monde presque vide)
set -eu
REV="${1:?révision git requise}"; shift || true
export PATH="$HOME/.roblox-tools/bin:$PATH"
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
git archive "$REV" default.project.json src | tar -x -C "$TMP"
lune run tools/run_emu.luau -- --root "$TMP" "$@"
