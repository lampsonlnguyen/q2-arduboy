#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
: "${SYSROOT:?Set SYSROOT to the Q2 glibc 2.28 NaN2008 firmware sysroot}"
: "${Q2_LIBCXX:?Set Q2_LIBCXX to the NaN2008 LLVM libc++/libc++abi install prefix}"
SYSROOT=$(cd "$SYSROOT" && pwd); Q2_LIBCXX=$(cd "$Q2_LIBCXX" && pwd)
export SYSROOT
sh "$ROOT/tools/fetch-core.sh"
SRC="$ROOT/deps/Ardens"
OUT="$ROOT/build/q2"
STAGE="$ROOT/dist/card/.arduboy"
mkdir -p "$OUT" "$STAGE/licenses"
for lib in libc.so.6 libm.so.6 libdl.so.2 libpthread.so.0 libgcc_s.so.1 ld-linux-mipsn8.so.1 libasound.so.2; do
    test -f "$SYSROOT/lib/$lib"
done
test -f "$Q2_LIBCXX/lib/libc++.a"
cat > "$OUT/toolchain.cmake" <<EOF
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR mips)
set(CMAKE_SYSROOT "$SYSROOT")
set(CMAKE_C_COMPILER clang)
set(CMAKE_CXX_COMPILER clang++)
set(CMAKE_C_COMPILER_TARGET mipsel-linux-gnu)
set(CMAKE_CXX_COMPILER_TARGET mipsel-linux-gnu)
set(CMAKE_C_FLAGS_INIT "-march=mips32r2 -mabi=32 -mfp64 -mnan=2008 -mabs=2008 -G0 -fPIC -ffunction-sections -fdata-sections")
set(CMAKE_CXX_FLAGS_INIT "-march=mips32r2 -mabi=32 -mfp64 -mnan=2008 -mabs=2008 -G0 -fPIC -ffunction-sections -fdata-sections -nostdinc++ -isystem $Q2_LIBCXX/include/c++/v1")
set(CMAKE_AR llvm-ar)
set(CMAKE_RANLIB llvm-ranlib)
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)
EOF
cmake -S "$SRC" -B "$OUT/core" -DCMAKE_TOOLCHAIN_FILE="$OUT/toolchain.cmake" \
  -DARDENS_LIBRETRO=ON -DARDENS_SDL=OFF -DLIBRETRO_STATIC=ON \
  -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DCMAKE_BUILD_TYPE=MinSizeRel
cmake --build "$OUT/core" --target ardens_libretro -j"${JOBS:-2}"
# The Q2 uses one native executable with a statically linked Ardens core.
# Host builds retain dlopen so the unmodified upstream DSO is still tested.
rm -f "$STAGE/ardens_libretro.so"
LIBRETRO_INCLUDE="$SRC/src/libretro_core" ARDENS_ARCHIVE="$OUT/core/ardens_libretro.a" \
  Q2_LIBCXX="$Q2_LIBCXX" sh "$ROOT/src/build.sh" "$STAGE/q2-arduboy"
# The ELF interpreter is not a library dependency; avoid loader allocator interposition.
if readelf -d "$STAGE/q2-arduboy" | grep NEEDED | grep -q ld-linux-mipsn8; then
    patchelf --remove-needed ld-linux-mipsn8.so.1 "$STAGE/q2-arduboy"
fi
cp "$ROOT/package/.arduboy/q2app" "$STAGE/"
# The languages Q2 Pod can be set to (tools/langpack.py).
python3 "$ROOT/tools/langpack.py" check
mkdir -p "$STAGE/lang"
cp "$ROOT"/lang/*.q2l "$STAGE/lang/"
cp "$ROOT/COPYING" "$STAGE/licenses/Q2-frontend-GPL-2.0.txt"
cp "$ROOT/src/FONT-LICENSE" "$STAGE/licenses/font.txt"
cp "$SRC/LICENSE.txt" "$STAGE/licenses/Ardens-MIT.txt"
# Preserve third-party notices shipped by the pinned upstream dependencies.
for d in miniz bitsery yyjson lzav; do
  for f in "$SRC/deps/$d"/LICENSE* "$SRC/deps/$d"/COPYING*; do
    [ -f "$f" ] && cp "$f" "$STAGE/licenses/$d-$(basename "$f")" || true
  done
done
readelf -h "$STAGE/q2-arduboy" | grep -i nan2008
readelf -h "$STAGE/q2-arduboy" | grep -E "Type:.*EXEC"
readelf -l "$STAGE/q2-arduboy" | grep -F '/lib/ld-linux-mipsn8.so.1'
mkdir -p "$ROOT/dist"
rm -f "$ROOT/dist/q2-arduboy.zip"
(cd "$ROOT/dist/card" && zip -qr ../q2-arduboy.zip .arduboy)
echo "Created $ROOT/dist/q2-arduboy.zip"
