#!/usr/bin/env bash
# Scénarios étendus de l'émulateur (docs/EXECUTION-REELLE.md) : toutes les campagnes de tools/emu/campaigns/, en parallèle.
# Chaque campagne démarre son propre monde (≈ 2 min de calcul) puis enchaîne ses scénarios : UNE ligne par scénario, OK ou KO.
# Hors de check-game (trop long) : à lancer avant une publication ou après un changement de fond.
#
# Usage : bash tools/emu_long.sh [--jobs N] [--list] [campagne ...]
#   sans argument : toutes les campagnes ; --jobs : processus en parallèle (défaut : nombre de cœurs, 4 au plus)
#   détail d'une campagne : lune run tools/run_campaign.luau -- <campagne> --verbose [--perf]
# Code de sortie : 0 si tous les scénarios sont OK, 1 sinon. Journaux complets : $EMU_LOG_DIR (défaut /tmp/emu-long).
set -u
export PATH="$HOME/.roblox-tools/bin:$PATH"
cd "$(dirname "$0")/.."
JOBS=$(nproc 2>/dev/null || echo 2); [ "$JOBS" -gt 4 ] && JOBS=4
LIST=0
NAMES=()
while [ $# -gt 0 ]; do
  case "$1" in
    --jobs) JOBS="$2"; shift ;;
    --list) LIST=1 ;;
    *) NAMES+=("$1") ;;
  esac
  shift
done
if [ ${#NAMES[@]} -eq 0 ]; then
  for f in tools/emu/campaigns/*.luau; do NAMES+=("$(basename "$f" .luau)"); done
fi
if [ $LIST -eq 1 ]; then printf '%s\n' "${NAMES[@]}"; exit 0; fi
LOG="${EMU_LOG_DIR:-/tmp/emu-long}"
mkdir -p "$LOG"
start=$(date +%s)
printf '%s\n' "${NAMES[@]}" | xargs -P "$JOBS" -I{} sh -c 'lune run tools/run_campaign.luau -- "$1" > "$2/$1.log" 2>&1; echo $? > "$2/$1.rc"' _ {} "$LOG"
fail=0; ok=0; ko=0
for n in "${NAMES[@]}"; do
  grep -E '^\[(OK |KO )\]|^ +\[FUITE' "$LOG/$n.log" || true
  rc=$(cat "$LOG/$n.rc" 2>/dev/null || echo 99)
  o=$(grep -c '^\[OK \]' "$LOG/$n.log"); k=$(grep -c '^\[KO \]' "$LOG/$n.log")
  ok=$((ok + o)); ko=$((ko + k))
  if [ "$rc" != "0" ]; then
    fail=1
    [ "$k" = "0" ] && { echo "[KO ] $n — la campagne s'est arrêtée (code $rc) : $(tail -n 3 "$LOG/$n.log" | tr '\n' ' ' | cut -c1-400)"; ko=$((ko + 1)); }
  fi
done
echo "== émulation étendue : ${#NAMES[@]} campagne(s), $ok scénario(s) OK, $ko KO, $(( $(date +%s) - start )) s — journaux : $LOG"
exit $fail
