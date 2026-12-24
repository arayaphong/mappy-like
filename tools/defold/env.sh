# Source this file: sets DEFOLD_DIR and DEFOLD_JAVA, and defines `bob`.
_HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$_HERE/common.sh"
DEFOLD_DIR=$(defold_default_dir)
DEFOLD_JAVA=$(find_java25 || true)
unset _HERE
export DEFOLD_DIR DEFOLD_JAVA
bob() { "$DEFOLD_JAVA" -jar "$DEFOLD_DIR/bob.jar" "$@"; }
