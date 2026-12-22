#!/bin/bash
# Everything the defold branch needs on a fresh machine, in one command:
#   1. tools/defold/setup.sh (Java 25 and the pinned Defold toolchain, unchanged)
#   2. luajit 2.1, for the quick development runs (MAPPY_DEFOLD_LUAJIT=1 tools/defold/mappy-headless)
# Usage: sudo bash tools/defold/setup-defold.sh   (DEFOLD_DIR is passed on to setup.sh)
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

bash "$HERE/setup.sh"

if ! command -v luajit >/dev/null; then
    if command -v apt-get >/dev/null; then
        apt-get update -qq
        DEBIAN_FRONTEND=noninteractive apt-get install -y -qq luajit
    elif command -v pacman >/dev/null; then
        pacman -S --needed --noconfirm luajit
    else
        echo "Install LuaJIT 2.1 first (package luajit)" >&2
        exit 1
    fi
fi
version=$(luajit -v)
case "$version" in
    "LuaJIT 2.1"*) echo "$version" ;;
    *) echo "Need LuaJIT 2.1, found: $version" >&2; exit 1 ;;
esac
