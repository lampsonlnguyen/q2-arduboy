#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SRC="$ROOT/deps/Ardens"
REV=5653e15d75e61ce748699bd8f3283deac52c829f
if [ ! -d "$SRC/.git" ]; then
    mkdir -p "$SRC"
    git -C "$SRC" init
    git -C "$SRC" remote add origin https://github.com/tiberiusbrown/Ardens.git
fi
if [ "$(git -C "$SRC" rev-parse HEAD 2>/dev/null || true)" != "$REV" ]; then
    git -C "$SRC" fetch --depth 1 origin "$REV"
    git -C "$SRC" checkout --detach FETCH_HEAD
fi
git -C "$SRC" submodule update --init --recursive --depth 1
