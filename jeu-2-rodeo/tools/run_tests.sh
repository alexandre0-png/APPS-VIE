#!/usr/bin/env bash
# Lance tous les tests Lune du Jeu 2 (logique pure, sans Roblox).
# Usage : jeu-2-rodeo/tools/run_tests.sh   (depuis n'importe quel dossier)
set -u
export PATH=/tmp/claude-0/cargo-out/bin:$HOME/.roblox-tools/bin:$HOME/.cargo/bin:$PATH
cd "$(dirname "$0")/.." || exit 2
if ! command -v lune >/dev/null 2>&1; then
  echo "[ABSENT] lune introuvable (scripts/setup-roblox-toolchain.sh)"; exit 2
fi
fail=0
for t in tests/*.luau; do
  echo "== $t"
  lune run "$t" || fail=1
done
exit $fail
