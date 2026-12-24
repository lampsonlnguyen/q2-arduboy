#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
sh "$ROOT/tools/fetch-core.sh"
SRC="$ROOT/deps/Ardens"
OUT="$ROOT/build/host"
mkdir -p "$OUT" "$OUT/data"
cmake -S "$SRC" -B "$OUT/core" -DARDENS_LIBRETRO=ON -DARDENS_SDL=OFF -DCMAKE_BUILD_TYPE=Release
cmake --build "$OUT/core" --target ardens_libretro -j"${JOBS:-2}"
cp "$OUT/core/ardens_libretro.so" "$OUT/"
cc -std=gnu11 -D_GNU_SOURCE -O2 -Wall -Wextra -Werror=implicit-function-declaration \
   -I"$SRC/src/libretro_core" "$ROOT/src/main.c" "$ROOT/src/q2_lang.c" "$ROOT/src/platform.c" \
   -lasound -ldl -lpthread -lm -o "$OUT/q2-arduboy"
"$OUT/q2-arduboy" --smoke "$SRC/bench/ardugolf.hex" "$OUT/data"
