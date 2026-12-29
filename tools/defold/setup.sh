#!/bin/bash
# Install the Defold command-line toolchain (bob.jar + Linux engines) at a pinned version.
# Usage: bash tools/defold/setup.sh
# Needs: Java 25 (bob.jar 1.14.x is built for class file 69; the JDK's jarsigner signs
# the Android build) and access to d.defold.com.
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$HERE/common.sh"
VERSION=1.14.2
SHA1=6e41e89fcfe6b560631b4387edbe3740c398f73c
DIR=$(defold_default_dir)
BASE=https://d.defold.com/archive/stable/$SHA1

JAVA=$(find_java25 || true)
# A Java 25 runtime without jarsigner still needs the JDK package.
if [ -z "$JAVA" ] || [ ! -x "${JAVA%/java}/jarsigner" ]; then
    if command -v apt-get >/dev/null; then
        run_as_root apt-get update -qq
        run_as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq openjdk-25-jdk-headless
    elif command -v dnf >/dev/null; then
        run_as_root dnf install -y java-25-openjdk-devel
    elif command -v pacman >/dev/null; then
        run_as_root pacman -S --needed --noconfirm jdk-openjdk
    elif command -v zypper >/dev/null; then
        run_as_root zypper --non-interactive install java-25-openjdk-devel
    elif command -v apk >/dev/null; then
        run_as_root apk add openjdk25
    else
        echo "Install a Java 25 JDK (java and jarsigner) first, then rerun this script." >&2
        exit 1
    fi
fi

JAVA=$(find_java25 || true)
if [ -z "$JAVA" ]; then
    echo "Java 25 is still unavailable after the package-manager step." >&2
    exit 1
fi
JARSIGNER="${JAVA%/java}/jarsigner"
if [ ! -x "$JARSIGNER" ]; then
    echo "Java 25 was found at $JAVA, but its JDK has no jarsigner command." >&2
    exit 1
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
