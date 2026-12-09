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
# Link the static archive as a DSO: the firmware loader runs C++ constructors.
# crtbegin is intentionally not taken from the host compiler.
cat > "$OUT/dso.c" <<'EOF'
__attribute__((visibility("hidden"))) void *__dso_handle = &__dso_handle;
extern void __cxa_finalize(void *);
__attribute__((destructor)) static void finish(void) { __cxa_finalize(__dso_handle); }
EOF
clang --target=mipsel-linux-gnu --sysroot="$SYSROOT" -march=mips32r2 -mabi=32 -mfp64 -mnan=2008 -mabs=2008 -G0 -fPIC -c "$OUT/dso.c" -o "$OUT/dso.o"
runtime=("$Q2_LIBCXX/lib/libc++.a")
if [ -f "$Q2_LIBCXX/lib/libc++abi.a" ]; then runtime+=("$Q2_LIBCXX/lib/libc++abi.a"); fi
libs=("$SYSROOT/lib/libm.so.6" "$SYSROOT/lib/libpthread.so.0" "$SYSROOT/lib/libdl.so.2" "$SYSROOT/lib/libc.so.6" "$SYSROOT/lib/libgcc_s.so.1")
if [ -f "$SYSROOT/lib/libatomic.so.1" ]; then libs+=("$SYSROOT/lib/libatomic.so.1"); fi
# libc++ embeds dependent-library directives (notably pthread). Resolve them
# exclusively against the firmware sysroot, never the host libraries.
ld.lld -m elf32ltsmip --sysroot="$SYSROOT" -L"$SYSROOT/lib" -shared --hash-style=sysv --gc-sections --no-undefined --eh-frame-hdr \
  --version-script="$SRC/src/libretro_core/link.T" -s -o "$STAGE/ardens_libretro.so" \
  "$OUT/dso.o" --whole-archive "$OUT/core/ardens_libretro.a" --no-whole-archive \
  --start-group "${runtime[@]}" "${libs[@]}" --end-group
LIBRETRO_INCLUDE="$SRC/src/libretro_core" sh "$ROOT/src/build.sh" "$STAGE/q2-arduboy"
# The ELF interpreter is not a library dependency; avoid loader allocator interposition.
if readelf -d "$STAGE/q2-arduboy" | grep NEEDED | grep -q ld-linux-mipsn8; then
    patchelf --remove-needed ld-linux-mipsn8.so.1 "$STAGE/q2-arduboy"
fi
cp "$ROOT/package/.arduboy/q2app" "$STAGE/"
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
readelf -h "$STAGE/ardens_libretro.so" | grep -i nan2008
readelf -l "$STAGE/q2-arduboy" | grep -F '/lib/ld-linux-mipsn8.so.1'
mkdir -p "$ROOT/dist"
rm -f "$ROOT/dist/q2-arduboy.zip"
(cd "$ROOT/dist/card" && zip -qr ../q2-arduboy.zip .arduboy)
echo "Created $ROOT/dist/q2-arduboy.zip"
