#!/bin/bash
# Everything the Defold project needs on a fresh machine, in one command:
#   1. tools/defold/setup.sh (Java 25 and the pinned Defold toolchain, unchanged)
#   2. luajit 2.1, for the quick development runs (MAPPY_DEFOLD_LUAJIT=1 tools/defold/mappy-headless)
# Usage: bash tools/defold/setup-defold.sh
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$HERE/common.sh"

bash "$HERE/setup.sh"

if ! command -v luajit >/dev/null; then
    if command -v apt-get >/dev/null; then
        run_as_root apt-get update -qq
        run_as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq luajit
    elif command -v dnf >/dev/null; then
        run_as_root dnf install -y luajit
    elif command -v pacman >/dev/null; then
        run_as_root pacman -S --needed --noconfirm luajit
    elif command -v zypper >/dev/null; then
        run_as_root zypper --non-interactive install luajit
    elif command -v apk >/dev/null; then
        run_as_root apk add luajit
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
