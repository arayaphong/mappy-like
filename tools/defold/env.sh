# Source this file: sets DEFOLD_DIR and DEFOLD_JAVA, and defines `bob`.
_HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$_HERE/common.sh"
DEFOLD_DIR=$(defold_default_dir)
DEFOLD_JAVA=$(find_java25 || true)
unset _HERE
export DEFOLD_DIR DEFOLD_JAVA
bob() { "$DEFOLD_JAVA" -jar "$DEFOLD_DIR/bob.jar" "$@"; }

# Each render density has its own source copy, generated atlas and Bob output.
# A regular build (including the editor and reference tests) stays at 1x.
prepare_defold_project() {
    local root=$1
    DEFOLD_PROJECT="$root/defold"
    DEFOLD_BUNDLES="$root/build/defold-bundle"
    if [[ ${2:-} == --[24]x ]]; then
        local scale=${2:2:1}
        DEFOLD_BUNDLES="$root/build/defold-${scale}x"
        DEFOLD_PROJECT="$DEFOLD_BUNDLES/project"
        mkdir -p "$DEFOLD_PROJECT"
        local part
        for part in android doors game.project headless.settings icon input main mappy render test touch vendor window-test.settings; do
            rm -rf "$DEFOLD_PROJECT/$part"
            cp -R "$root/defold/$part" "$DEFOLD_PROJECT/"
        done
        python3 "$root/tools/defold/sync-assets.py" --render-scale "$scale" --output-dir "$DEFOLD_PROJECT/generated"
    else
        python3 "$root/tools/defold/sync-assets.py" --quiet
    fi
}
