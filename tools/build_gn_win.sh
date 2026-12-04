#!/bin/sh
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REV=b2afae122eeb6ce09c52d63f67dc53fc517dbdc8
DIR="$ROOT/third_party/gn-src"
if [ ! -x "$DIR/out/gn.exe" ]; then
    rm -rf "$DIR"
    mkdir -p "$DIR"
    git -C "$DIR" init -q
    git -C "$DIR" remote add origin https://gn.googlesource.com/gn
    git -C "$DIR" fetch -q --depth 1 origin "$REV"
    git -C "$DIR" checkout -q FETCH_HEAD
    python3 "$DIR/build/gen.py" --no-last-commit-position
    # Generate with MSVC
    cd "$DIR/out" && python3 ../build/gen.py --no-last-commit-position
    ninja -C "$DIR/out" gn
fi
# Output the path (on Windows this will be a .exe)
if [ -x "$DIR/out/gn.exe" ]; then
    echo "$DIR/out/gn.exe"
else
    echo "$DIR/out/gn"
fi