#!/usr/bin/env bash
# Alvo Android do Recompendium: scripts/port-android.sh <nome> <rom.gba> [id.do.app]
# Gera build/android-<nome>/<nome>.apk (ARM64, nativo) com ROM e BIOS EMBUTIDAS:
# o APK é só da instância do dono, nunca publicar.
# Requer: ANDROID_HOME (SDK com NDK 27.1.12297006), JAVA_HOME (JDK 17), gradle 8.11+ no PATH.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
[ $# -ge 2 ] || { echo "uso: $0 <nome> <rom.gba> [id.do.app]" >&2; exit 2; }
name="$1"; rom="$(realpath "$2")"
appid="${3:-dev.recompendium.gba.$(echo "$name" | tr -c 'a-zA-Z0-9\n' '_' | tr 'A-Z' 'a-z' | sed 's/^\([0-9]\)/g\1/')}"
work="$root/games/android-$name"
out="$root/build/android-$name"
[ -x "$root/build/gba_recompile" ] || { echo "erro: rode scripts/setup.sh antes" >&2; exit 1; }
[ -f "$root/platform/android/third_party/SDL/CMakeLists.txt" ] || \
  git -C "$root" submodule update --init platform/android/third_party/SDL
bios=""
for c in "${GBA_BIOS:-}" "$(dirname "$rom")/bios/gba_bios.bin" "$root/bios/gba_bios.bin"; do
  [ -n "$c" ] && [ -f "$c" ] && { bios="$c"; break; }
done
[ -n "$bios" ] || { echo "erro: BIOS do GBA não encontrada (gba_bios.bin em <pasta da ROM>/bios/ ou GBA_BIOS=)" >&2; exit 1; }
sha1() { sha1sum "$1" | cut -d' ' -f1; }
rom_sha=$(sha1 "$rom")

echo "== [1/3] BIOS recompilada"
gen_bios="$root/build/generated_bios"
if [ ! -s "$gen_bios/bios_recompiled.cpp" ]; then
  "$root/build/gba_recompile" --bios "$bios" --config "$root/bios/gba_bios.toml" --out "$gen_bios" > /dev/null
fi

echo "== [2/3] recompilando o cartucho"
rm -rf "$work"; mkdir -p "$work"
GBARECOMP_CORE="$root/build/gba_recompile" python3 "$root/tools/cli.py" build \
  --rom "$rom" --output "$work/project" --force > "$work/recompile.log" 2>&1 \
  || { tail -20 "$work/recompile.log" >&2; echo "erro: o recompilador falhou neste cartucho" >&2; exit 1; }
# caminhos relativos a variants/game/ dentro dos arquivos privados do app
cat > "$work/game.toml" <<EOF
[game]
name = "$name"
[bios]
path = "../../bios/gba_bios.bin"
sha1 = "$(sha1 "$bios")"
[rom]
path = "../../roms/game.gba"
sha1 = "$rom_sha"
EOF

echo "== [3/3] compilando o APK (arm64-v8a)"
cp -r "$root/packaging/android/android" "$work/android"
echo "sdk.dir=$ANDROID_HOME" > "$work/android/local.properties"
res="$work/android/app/src/main/res"
mkdir -p "$res/values"
cp -r "$root/platform/android/third_party/SDL/android-project/app/src/main/res/"mipmap-* "$res/"
# aapt2: escapar \ ' " além das entidades XML
label=$(printf '%s' "$name" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e "s/[\\'\"]/\\\\&/g")
printf '<?xml version="1.0" encoding="utf-8"?>\n<resources><string name="app_name">%s</string></resources>\n' "$label" > "$res/values/strings.xml"
gradle --no-daemon -q -p "$work/android" :app:assembleRelease \
  -PgbarecompRoot="$root" -PgbaAppId="$appid" -PgbaTitle="$name" \
  -PgbaRomSha1="$rom_sha" -PgbaRomSize="$(stat -c %s "$rom")" \
  -PgbaGameToml="$work/game.toml" -PgbaGameProject="$work/project" -PgbaBiosGen="$gen_bios" \
  -PgbaAbis=arm64-v8a -PgbaNativeJobs="${JOBS:-6}" \
  -PprivateRom="$rom" -PprivateBios="$bios" > "$work/gradle.log" 2>&1 \
  || { grep -E "error|FAILED|What went wrong" -A3 "$work/gradle.log" | tail -30 >&2; echo "erro: falha no build do APK" >&2; exit 1; }

rm -rf "$out"; mkdir -p "$out"
cp "$work"/android/app/build/outputs/apk/release/*.apk "$out/$name.apk"
rm -rf "$work"   # C++ gerado e objetos nativos são grandes e saem de novo a cada build
echo "== pronto: $out/$name.apk"
