#!/bin/bash

defold_default_dir() {
    if [ -n "${DEFOLD_DIR:-}" ]; then
        printf '%s\n' "$DEFOLD_DIR"
    elif [ -f /opt/defold/VERSION ]; then
        printf '%s\n' /opt/defold
    else
        printf '%s\n' "${XDG_DATA_HOME:-$HOME/.local/share}/defold"
    fi
}

# Bash 3.2 (macOS) runs everything below, with no external command except java itself.
is_java25() {
    local output line
    output=$("$1" -version 2>&1) || return 1
    while IFS= read -r line; do
        case "$line" in
            # The JVM echoes JAVA_TOOL_OPTIONS and _JAVA_OPTIONS before the version.
            "Picked up "*) ;;
            *' version "25"'*|*' version "25.'*) return 0 ;;
        esac
    done <<< "$output"
    return 1
}

# Print the first Java 25: DEFOLD_JAVA, PATH, JAVA_HOME, then the usual install folders.
find_java25() {
    local candidate
    for candidate in \
        "${DEFOLD_JAVA:-}" \
        "$(type -P java || true)" \
        "${JAVA_HOME:+$JAVA_HOME/bin/java}" \
        /usr/lib/jvm/*/bin/java \
        /usr/lib64/jvm/*/bin/java \
        /usr/local/openjdk*/bin/java \
        /Library/Java/JavaVirtualMachines/*/Contents/Home/bin/java \
        /opt/homebrew/opt/openjdk*/bin/java \
        /usr/local/opt/openjdk*/bin/java
    do
        # An unmatched pattern stays as text, which cannot run either.
        if [ -n "$candidate" ] && is_java25 "$candidate"; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
}

run_as_root() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@"
    elif command -v doas >/dev/null 2>&1; then
        doas "$@"
    else
        echo "Root privileges are required to install system packages." >&2
        echo "Install Java 25 and LuaJIT 2.1 with your package manager, then rerun this script." >&2
        return 1
    fi
}
