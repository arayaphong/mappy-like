"""Check the actual resources selected by Bob, including transitive dependencies."""

import json
import sys
from pathlib import Path

EXCLUDED_MODULES = {
    "/main/headless.collectionc", "/main/headless.scriptc",
    "/main/run_args.luac", "/main/touch_script.luac",
    "/mappy/app/headless_runner.luac", "/mappy/app/input_script.luac",
    "/mappy/support/json_out.luac", "/mappy/world/cat_side_script.luac",
    "/mappy/scenes/demo_script.luac", "/mappy/world/demo_cat_script.luac",
}
REQUIRED = {
    "/doors/b.factoryc", "/doors/b.modelc", "/doors/d.factoryc", "/doors/d.modelc", "/doors/door.materialc",
    "/render/gosenzo.modelc", "/render/gosenzo.materialc", "/render/after_gosenzo.meshc", "/generated/gosenzo.texturec",
    "/render/meowky.modelc", "/render/meowky.materialc", "/render/after_meowky.meshc",
    "/generated/meowky_generated_0.animationsetc", "/generated/meowky.skeletonc", "/generated/meowky_clips.luac",
    "/render/ghost.factoryc", "/render/ghost.modelc", "/render/ghost.materialc",
    "/render/goro.modelc", "/render/goro.materialc", "/render/after_goro.meshc",
    "/generated/goro_generated_0.animationsetc", "/generated/goro.skeletonc", "/generated/goro_clips.luac",
    "/render/player.modelc", "/render/player.materialc", "/render/after_player.meshc",
    "/generated/mappy_generated_0.animationsetc", "/generated/mappy.skeletonc", "/generated/mappy_clips.luac",
    "/render/neon.meshc", "/render/neon.materialc", "/generated/atlas.texturec",
    "/render/mappy.fontc", "/render/bg_text.goc", "/render/fg_text.goc", "/render/overlay_text.goc",
    "/main/main.collectionc", "/main/game.scriptc", "/main/game_loop.luac",
    "/main/drawlist_renderer.luac", "/main/renderer/batch.luac", "/main/renderer/actors.luac",
    "/main/renderer/sprites.luac", "/main/renderer/doors.luac", "/main/renderer/trampolines.luac",
    "/main/renderer/ui.luac",
    "/mappy/app/map_session.luac", "/mappy/app/progress.luac", "/main/save_file.luac",
    "/mappy/scenes/world_map_scene.luac", "/mappy/scenes/player_name_scene.luac", "/mappy/scenes/ending_scene.luac",
    "/mappy/app/game_session.luac", "/touch/touch.gui_scriptc",
    "/mappy/scenes/boot_self_test_scene.luac", "/mappy/scenes/sprite_test_scene.luac",
    "/mappy/scenes/demo_rounds.luac", "/mappy/scenes/demo_controls.luac",
    "/mappy/scenes/demo_goal.luac", "/mappy/scenes/demo_routes.luac", "/mappy/scenes/demo_flight.luac",
    "/mappy/scenes/demo_danger.luac", "/mappy/scenes/demo_doors.luac",
    "/mappy/scenes/demo_tactics.luac",
}


def check(path):
    graph = json.loads(path.read_text())
    paths = {node["path"] for node in graph["nodes"]}
    leaked = {p for p in paths if p.startswith(("/test/", "/generated/test_")) or p in EXCLUDED_MODULES}
    missing = REQUIRED - paths
    if leaked or missing:
        raise SystemExit(f"{path}: excluded dependencies {sorted(leaked)}, missing game files {sorted(missing)}")
    print(f"ok: {path} contains the game entry and no test runners or scripted demo modules")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        raise SystemExit("usage: check_defold_release.py PATH/TO/game.graph.json [...]")
    for arg in sys.argv[1:]:
        check(Path(arg))
