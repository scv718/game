#!/usr/bin/env bash
# 전체 테스트를 하나씩 돌려 결과 한 줄씩 남긴다. 사용: tools/run_all_tests.sh <요약파일> [테스트이름...]
G="/c/Users/skfnx/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.1-stable_win64_console.exe"
OUT="$1"; shift
LOGDIR="${OUT%.txt}_logs"
mkdir -p "$LOGDIR"
: > "$OUT"
if [ "$#" -gt 0 ]; then names="$*"; else names=$(ls tests/*.gd | sed 's#tests/##; s#\.gd$##'); fi
for t in $names; do
  timeout 300 "$G" --headless --audio-driver Dummy --path . -s "res://tests/$t.gd" > "$LOGDIR/$t.log" 2>&1
  code=$?
  p=$(grep -c '^PASS' "$LOGDIR/$t.log"); f=$(grep -c '^FAIL' "$LOGDIR/$t.log"); e=$(grep -c 'SCRIPT ERROR' "$LOGDIR/$t.log")
  echo "$t exit=$code pass=$p fail=$f script_errors=$e" >> "$OUT"
done
echo DONE >> "$OUT"
