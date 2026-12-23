#!/bin/bash
# The Android engine with the native extension of tools/defold/android-extension/ (vibration).
# Prints a folder to put before bob.jar on Java's class path (tools/defold/bundle.sh does).
# Defold compiles native code on its build server, https://build.defold.com. An empty project is
# sent there, with nothing of the game in it: only the extension's source goes out. The result is kept in
# build/defold-android-engine/ and made again when the extension or the Defold version changes.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
. "$ROOT/tools/defold/env.sh"
EXT="$ROOT/tools/defold/android-extension"
key=$( (cat "$DEFOLD_DIR/VERSION"; cd "$EXT"; find . -type f | sort | xargs sha256sum) | sha256sum | cut -c1-16)
out="$ROOT/build/defold-android-engine/$key"
lib="$out/libexec/arm64-android/libdmengine_release.so"
if [ ! -f "$lib" ]; then
    tmp=$(mktemp -d)
    proxy=
    trap '[ -z "$proxy" ] || kill "$proxy"; rm -rf "$tmp"' EXIT
    cp -r "$EXT/." "$tmp/"
    printf '[project]\ntitle = Engine\n[bootstrap]\nmain_collection = /main.collectionc\n[input]\ngame_binding = /builtins/input/all.input_bindingc\n[android]\npackage = com.example.engine\n' >"$tmp/game.project"
    printf 'name: "main"\n' >"$tmp/main.collection"
    server=https://build.defold.com
    if [ -n "${HTTPS_PROXY:-}" ]; then
        # Bob's client does not use a proxy, so go through a small local relay that does.
        python3 "$ROOT/tools/defold/build-server-relay.py" "$tmp/port" >&2 &
        proxy=$!
        for _ in $(seq 50); do [ -s "$tmp/port" ] && break; sleep 0.1; done
        server=http://127.0.0.1:$(cat "$tmp/port")
    fi
    echo "android-engine: compiling on build.defold.com" >&2
    (cd "$tmp" && bob --platform armv7-android --architectures arm64-android --variant release \
        --build-server "$server" build) >"$tmp/log" 2>&1 || { cat "$tmp/log" >&2; exit 1; }
    made=$(find "$tmp/build" -name "libdmengine*.so" | head -1)
    [ -n "$made" ] || { echo "android-engine: the server sent no engine" >&2; find "$tmp/build" >&2; exit 1; }
    mkdir -p "$(dirname "$lib")"
    # Without the debug symbols, like the engine in bob.jar.
    python3 -c 'import sys, zipfile; z = zipfile.ZipFile(sys.argv[1]); [z.extract("libexec/x86_64-linux/" + n, sys.argv[2]) for n in ("strip_android", "libc++.so.1")]' \
        "$DEFOLD_DIR/bob.jar" "$tmp"
    chmod +x "$tmp/libexec/x86_64-linux/strip_android"
    LD_LIBRARY_PATH="$tmp/libexec/x86_64-linux" "$tmp/libexec/x86_64-linux/strip_android" --strip-unneeded -o "$lib.new" "$made"
    mv "$lib.new" "$lib"
fi
echo "$out"
