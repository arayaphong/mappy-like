# Source this file: sets DEFOLD_DIR and DEFOLD_JAVA, and defines `bob`.
_HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$_HERE/common.sh"
DEFOLD_DIR=$(defold_default_dir)
DEFOLD_JAVA=$(find_java25 || true)
unset _HERE
export DEFOLD_DIR DEFOLD_JAVA
bob() { "$DEFOLD_JAVA" -jar "$DEFOLD_DIR/bob.jar" "$@"; }

# Profiling instruments a disposable copy of the release project.
stage_defold_project() {
    local root=$1 project=$2 part
    local parts=(android doors game.project icon input main mappy render touch vendor)
    if [[ "$project" != "$root"/build/* ]]; then
        echo "Expected an isolated project under $root/build" >&2
        return 2
    fi
    mkdir -p "$project"
    for part in "${parts[@]}"; do
        rm -rf "$project/$part"
        cp -R "$root/defold/$part" "$project/"
    done
    python3 "$root/tools/defold/sync-assets.py" --output-dir "$project/generated"
}
