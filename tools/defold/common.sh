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

find_java25() {
    if [ -n "${DEFOLD_JAVA:-}" ] && "$DEFOLD_JAVA" -version >/dev/null 2>&1; then
        case "$("$DEFOLD_JAVA" -version 2>&1 | head -1)" in
            *\"25\"*|*\"25.*) printf '%s\n' "$DEFOLD_JAVA"; return ;;
        esac
    fi

    local candidate
    while IFS= read -r candidate; do
        case "$("$candidate" -version 2>&1 | head -1)" in
            *\"25\"*|*\"25.*)
                printf '%s\n' "$candidate"
                return
                ;;
        esac
    done < <(
        {
            command -v java 2>/dev/null || true
            find /usr/lib/jvm -path '*/bin/java' -type f 2>/dev/null || true
        } | awk '!seen[$0]++'
    )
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
