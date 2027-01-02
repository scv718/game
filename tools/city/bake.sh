#!/usr/bin/env bash
# 도시 모델 굽기. 게임 전체를 띄우지 않도록 필요한 스크립트 셋만 담은 임시 프로젝트에서 돌리고 결과만 가져온다.
#   TWIN_HOME=<원본 phase3c 폴더> GODOT=<godot 실행 파일> bash tools/city/bake.sh
set -e
here=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/scripts" "$tmp/tools/city"
cp "$here/scripts/fortress_layout_3d.gd" "$here/scripts/city_ruin_3d.gd" "$tmp/scripts/"
cp "$here/tools/city/bake_city.gd" "$tmp/tools/city/"
printf 'config_version=5\n[application]\nconfig/name="bake"\n' > "$tmp/project.godot"
"$GODOT" --headless --path "$tmp" -s res://tools/city/bake_city.gd | tee "$tmp/log"
grep -q "BAKE DONE" "$tmp/log"
mkdir -p "$here/assets/production/twin_city" "$here/shaders/city"
cp "$tmp"/assets/production/twin_city/* "$here/assets/production/twin_city/"
for s in "$tmp"/shaders/city/*.gdshader; do [ -f "$here/shaders/city/$(basename "$s")" ] || cp "$s" "$here/shaders/city/"; done
