.PHONY: defold test-attract test-intent test-defold test-defold-allocations rip-assets check-assets
.PHONY: rip-reference-assets check-reference-assets migrate-assets

defold:
	tools/defold/build.sh

rip-assets:
	python3 tools/lib/runtime_assets.py --prepare

check-assets:
	python3 tools/lib/runtime_assets.py

rip-reference-assets:
	python3 tools/lib/runtime_assets.py --references --prepare

check-reference-assets:
	python3 tools/lib/runtime_assets.py --references

migrate-assets:
	python3 tools/lib/runtime_assets.py --migrate

test-attract: defold
	python3 tests/check_attract_replay.py

test-intent: defold
	python3 tests/check_intent_baseline.py
	python3 tests/check_defold_divergences.py

# Independent of frame timing and the Android profiling build.
test-defold-allocations:
	python3 tools/defold/sync-assets.py --quiet --skip-gamepads
	luajit -joff tests/defold_allocations.lua --check
	python3 tests/check_defold_allocation_guard.py

# The still pictures and the on-screen controls need a display server to draw into, so they run
# only where xvfb-run (and, for the pictures, ImageMagick's import) exists.
# This suite also renders the test-only start-up parade (D001).
test-defold:
	python3 tests/check_defold_java.py
	python3 tests/check_defold_rebuild.py
	python3 tests/check_defold_still_verify.py
	tools/defold/build.sh --boot-sprites
	python3 tests/check_defold_house.py
	python3 tests/check_runtime_assets.py
	python3 tests/check_defold_support.py --no-build
	python3 tests/check_defold_drawlist.py
	luajit -joff tests/defold_allocations.lua --check
	python3 tests/check_defold_profile.py
	luajit tests/defold_input_check.lua
	luajit tests/defold_demo_rounds_check.lua
	luajit tests/defold_demo_controls_check.lua
	luajit tests/defold_demo_routes_check.lua
	luajit tests/defold_demo_goal_check.lua
	luajit tests/defold_demo_danger_check.lua
	luajit tests/defold_demo_doors_check.lua
	luajit tests/defold_demo_tactics_check.lua
	luajit tests/defold_demo_rate_check.lua
	luajit tests/defold_demo_check.lua
	luajit tests/defold_motion_check.lua
	luajit tests/defold_cat_ai_check.lua
	luajit tests/defold_cat_ground_check.lua
	luajit tests/defold_cat_shaft_check.lua
	luajit tests/defold_cat_draw_check.lua
	luajit tests/defold_mappy_check.lua
	luajit tests/defold_mappy_ground_check.lua
	luajit tests/defold_mappy_shaft_check.lua
	luajit tests/defold_mappy_draw_check.lua
	luajit tests/defold_mansion_draw_check.lua
	luajit tests/defold_mansion_hazards_check.lua
	luajit tests/defold_mansion_doors_check.lua
	luajit tests/defold_mansion_wave_check.lua
	luajit tests/defold_mansion_cats_check.lua
	luajit tests/defold_behavior_scenes_check.lua
	node tools/mappy-3d/check.mjs --defold
	luajit tests/defold_goro_check.lua
	node tools/goro-3d/check.mjs --defold
	luajit tests/defold_meowky_check.lua
	node tools/meowky-3d/check.mjs --defold
	luajit tests/defold_gosenzo_check.lua
	luajit tests/defold_bonus_check.lua
	luajit tests/defold_bonus_course_check.lua
	luajit tests/defold_bonus_motion_check.lua
	luajit tests/defold_bonus_goro_check.lua
	luajit tests/defold_bonus_last_fall_check.lua
	luajit tests/defold_bonus_upper_check.lua
	luajit tests/defold_demo_map_check.lua
	luajit tests/defold_bonus_view_check.lua
	luajit tests/defold_last_item_check.lua
	luajit tests/defold_restart_check.lua
	luajit tests/defold_world_map_check.lua
	luajit tests/defold_skills_check.lua
	luajit tests/defold_adrenaline_check.lua
	luajit tests/defold_clover_check.lua
	luajit tests/defold_play_phases_check.lua
	python3 tests/check_defold_clean_source.py
	python3 tests/check_defold_schema.py --no-build
	python3 tests/check_defold_pause.py --no-build
	python3 tests/check_defold_divergences.py
	python3 tools/transition-matrix.py check --program tools/defold/mappy-headless --no-cache
	@if command -v xvfb-run >/dev/null && command -v import >/dev/null; then \
	    python3 tools/defold/still-diff.py --set && python3 tests/check_defold_screen.py && \
	    python3 tests/check_defold_density.py; \
	else \
	    echo "test-defold: still pictures skipped (needs xvfb-run and ImageMagick import)"; \
	fi
	@if command -v xvfb-run >/dev/null; then \
	    python3 tests/check_defold_touch.py --no-build; \
	else \
	    echo "test-defold: on-screen controls skipped (needs xvfb-run)"; \
	fi
