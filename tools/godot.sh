#!/bin/sh
# Wrapper per macOS/Linux. Uso: GODOT=/percorso/godot sh tools/godot.sh <import|play|editor|test [suite]>
# NON ancora provato su una macchina reale: vedi docs/STATUS.md.
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd)
G=${GODOT:-godot}
CMD=${1:-play}
case "$("$G" --version)" in 4.8.stable*) ;; *) echo "Serve Godot 4.8-stable" >&2; exit 2 ;; esac
case "$CMD" in
  import) "$G" --headless --path "$ROOT" --import ;;
  play) [ -d "$ROOT/.godot" ] || "$G" --headless --path "$ROOT" --import; "$G" --path "$ROOT" ;;
  editor) "$G" --path "$ROOT" --editor ;;
  test)
    bad=0
    for s in ${2:-core streaming player walk10 vehicle worm ride1 ride2 ride3 rideedge ui story replay}; do
      if "$G" --headless --fixed-fps 60 --path "$ROOT" -- --qa=test "--suite=$s" "--tag=$s"; then echo "PASS $s"; else echo "FAIL $s"; bad=1; fi
    done
    exit $bad ;;
  *) echo "Comando sconosciuto: $CMD" >&2; exit 2 ;;
esac
