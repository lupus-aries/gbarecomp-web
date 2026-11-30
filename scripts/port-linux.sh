#!/usr/bin/env bash
# Alvo Linux do Recompendium: scripts/port-linux.sh <nome> <rom.gba>
# Gera build/linux-<nome>/<nome>.tar.gz (x86_64 nativo) com ROM e BIOS DENTRO:
# o pacote é só da instância do dono, nunca publicar. Mesma raiz genérica do Android (packaging/android).
# RC_LINUX_WORK: outro disco para o C++ gerado e os objetos.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
[ $# -ge 2 ] || { echo "uso: $0 <nome> <rom.gba>" >&2; exit 2; }
name="$1"; rom="$(realpath "$2")"
work="${RC_LINUX_WORK:-$root/games}/linux-$name"
out="$root/build/linux-$name"
[ -x "$root/build/gba_recompile" ] || { echo "erro: rode scripts/setup.sh antes" >&2; exit 1; }
bios=""
for c in "${GBA_BIOS:-}" "$(dirname "$rom")/bios/gba_bios.bin" "$root/bios/gba_bios.bin"; do
  [ -n "$c" ] && [ -f "$c" ] && { bios="$c"; break; }
done
[ -n "$bios" ] || { echo "erro: BIOS do GBA não encontrada (gba_bios.bin em <pasta da ROM>/bios/ ou GBA_BIOS=)" >&2; exit 1; }
sha1() { sha1sum "$1" | cut -d' ' -f1; }

echo "== [1/3] recompilando o cartucho"
rm -rf "$work"; mkdir -p "$work"
GBARECOMP_CORE="$root/build/gba_recompile" python3 "$root/tools/cli.py" build \
  --rom "$rom" --output "$work/project" --force > "$work/recompile.log" 2>&1 \
  || { tail -20 "$work/recompile.log" >&2; echo "erro: o recompilador falhou neste cartucho" >&2; exit 1; }

echo "== [2/3] compilando para x86_64"
cmake -S "$root/packaging/android" -B "$work/build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DGBARECOMP_ROOT="$root" -DGBA_GAME_PROJECT="$work/project" > "$work/linux.log" 2>&1 \
  || { grep -A5 'CMake Error' "$work/linux.log" >&2; exit 1; }
ninja -C "$work/build" -j"${JOBS:-$(nproc)}" main >> "$work/linux.log" 2>&1 \
  || { grep -m5 -E 'error|FAILED' "$work/linux.log" >&2; exit 1; }

echo "== [3/3] pacote"
p="$out/$name"
rm -rf "$out"; mkdir -p "$p/variants/game" "$p/bios" "$p/roms"
strip -o "$p/game" "$work/build/main"
cp "$rom" "$p/roms/game.gba"; cp "$bios" "$p/bios/gba_bios.bin"
# caminhos relativos a variants/game/, como no APK
cat > "$p/variants/game/game.toml" <<TOML
[game]
name = "$name"
[bios]
path = "../../bios/gba_bios.bin"
sha1 = "$(sha1 "$bios")"
[rom]
path = "../../roms/game.gba"
sha1 = "$(sha1 "$rom")"
TOML
printf '#!/bin/sh\ncd "$(dirname "$0")" && exec ./game --config variants/game/game.toml "$@"\n' > "$p/$name"
chmod +x "$p/$name"
tar -C "$out" -czf "$out/$name.tar.gz" "$name"
rm -rf "$work" "$p"   # C++ gerado e objetos são grandes e saem de novo a cada build
echo "== pronto: $out/$name.tar.gz"
