#!/bin/bash
# Runs the smoke test at the screen sizes of the supported handhelds.
# Needs LÖVE 11.5, and xvfb when there is no display.
# Usage: tests/run.sh [WIDTHxHEIGHT ...]
set -euo pipefail
cd "$(dirname "$0")/.."

sizes=("$@")
[ ${#sizes[@]} -gt 0 ] || sizes=(480x320 640x480 720x480 720x720 854x480 960x544 1024x768 1280x720 1280x800 1920x1080 1920x1152)

run=()
[ -n "${DISPLAY:-}" ] || run=(xvfb-run -a -s "-screen 0 2048x1280x24")

rm -rf tests/out
mkdir -p tests/out/game
cp src/* tests/out/game/
cat tests/smoke.lua >> tests/out/game/main.lua

for size in "${sizes[@]}"; do
  # The play-through starts in French, then switches to English.
  export LC_ALL= LANG=fr_FR.UTF-8
  export TEST_SIZE="$size" PLEINEFFET_WINDOWED=1 XDG_DATA_HOME="$PWD/tests/out/$size"
  mkdir -p "$XDG_DATA_HOME"
  timeout 180 "${run[@]}" love tests/out/game > "$XDG_DATA_HOME/log.txt" 2>&1 || true
  if ! grep "SMOKE TEST OK" "$XDG_DATA_HOME/log.txt"; then
    cat "$XDG_DATA_HOME/log.txt"
    echo "FAILED at $size"
    exit 1
  fi
done
