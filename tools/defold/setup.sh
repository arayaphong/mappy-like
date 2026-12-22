#!/bin/bash
# Install the Defold command-line toolchain (bob.jar + Linux engines) at a pinned version.
# Usage: sudo bash tools/defold/setup.sh   (DEFOLD_DIR overrides /opt/defold)
# Needs: Java 25 (bob.jar 1.14.x is built for class file 69; the JDK's jarsigner signs
# the Android build) and access to d.defold.com.
set -euo pipefail
VERSION=1.14.2
SHA1=6e41e89fcfe6b560631b4387edbe3740c398f73c
DIR=${DEFOLD_DIR:-/opt/defold}
BASE=https://d.defold.com/archive/stable/$SHA1

if ! ls /usr/lib/jvm/java-25-openjdk-*/bin/jarsigner >/dev/null 2>&1; then
    if command -v apt-get >/dev/null; then
        apt-get update -qq
        DEBIAN_FRONTEND=noninteractive apt-get install -y -qq openjdk-25-jdk-headless
    else
        echo "Install a Java 25 JDK first (e.g. pacman -S jdk-openjdk)" >&2
        exit 1
    fi
fi

mkdir -p "$DIR"
if [ "$(cat "$DIR/VERSION" 2>/dev/null)" != "$VERSION" ]; then
    for f in bob/bob.jar engine/x86_64-linux/dmengine engine/x86_64-linux/dmengine_headless; do
        curl -sSfL -o "$DIR/$(basename "$f").part" "$BASE/$f"
        mv "$DIR/$(basename "$f").part" "$DIR/$(basename "$f")"
    done
    chmod +x "$DIR/dmengine" "$DIR/dmengine_headless"
    echo "$VERSION" > "$DIR/VERSION"
fi
echo "Defold $VERSION ready in $DIR"
