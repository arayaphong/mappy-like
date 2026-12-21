#!/bin/bash
# Build a throwaway one-script project with bob and run it in the headless engine.
# Passes when the script prints its marker after 60 updates and the engine exits 0.
set -euo pipefail
. "$(dirname "$0")/env.sh"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/main"
cat > "$WORK/game.project" <<'P'
[project]
title = smoke

[bootstrap]
main_collection = /main/main.collectionc

[input]
game_binding = /builtins/input/all.input_bindingc

[display]
width = 224
height = 288
P
cat > "$WORK/main/main.collection" <<'P'
name: "main"
embedded_instances {
  id: "go"
  data: "components {\n  id: \"main\"\n  component: \"/main/main.script\"\n}\n"
}
P
cat > "$WORK/main/main.script" <<'P'
local updates = 0
function update(self, dt)
  updates = updates + 1
  if updates == 60 then print("SMOKE_OK " .. sys.get_engine_info().version); sys.exit(0) end
end
P
(cd "$WORK" && bob --variant headless --platform x86_64-linux build >/dev/null 2>&1) || {
    echo "FAIL: bob build"; (cd "$WORK" && bob --variant headless --platform x86_64-linux build 2>&1 | grep ERROR); exit 1; }
out=$(cd "$WORK/build/default" && timeout 30 "$DEFOLD_DIR/dmengine_headless" ./game.projectc 2>&1)
if grep -q SMOKE_OK <<<"$out"; then grep -o 'SMOKE_OK.*' <<<"$out"; else echo "FAIL: engine run"; echo "$out" | tail -20; exit 1; fi
