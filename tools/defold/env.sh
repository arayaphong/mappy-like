# Source this file: sets DEFOLD_DIR and DEFOLD_JAVA, and defines `bob`.
DEFOLD_DIR=${DEFOLD_DIR:-/opt/defold}
DEFOLD_JAVA=${DEFOLD_JAVA:-$(ls /usr/lib/jvm/java-25-openjdk-*/bin/java 2>/dev/null | head -1)}
export DEFOLD_DIR DEFOLD_JAVA
bob() { "$DEFOLD_JAVA" -jar "$DEFOLD_DIR/bob.jar" "$@"; }
