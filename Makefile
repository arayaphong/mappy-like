# MAME master: a worktree of the release in third_party/mame.revision, built with
# only the mappy driver. It stays out of this repository's history.
MAME_DIR := third_party/mame
MAME_GIT := third_party/mame.git
MAME_TAG := $(word 1,$(file < third_party/mame.revision))
MAME_COMMIT := $(word 2,$(file < third_party/mame.revision))
MAME_FLAGS := SUBTARGET=mappy SOURCES=src/mame/namco/mappy.cpp TOOLS=0 USE_QTDEBUG=0 \
              NO_USE_PORTAUDIO=1 NO_USE_PULSEAUDIO=1 NO_USE_PIPEWIRE=1 NO_USE_MIDI=1

.PHONY: mame reimpl test-attract test-intent test-defold test-defold-allocations rip-assets check-assets

reimpl:
	+$(MAKE) -C reimpl

rip-assets:
	python3 tools/lib/runtime_assets.py --prepare

check-assets:
	python3 tools/lib/runtime_assets.py

test-attract: reimpl
	python3 tests/check_attract_replay.py

test-intent: reimpl
	python3 tests/check_range_and_assets.py --clean-source-only
	python3 tests/check_joystick_setup.py
	python3 tests/check_trace_state.py
	python3 tests/check_transition_matrix.py
	python3 tests/check_intent_baseline.py
	python3 tools/intent-check.py verify --all

# Independent of frame timing and the Android profiling build.
test-defold-allocations:
	python3 tools/defold/sync-assets.py --quiet --skip-gamepads
	luajit -joff tests/defold_allocations.lua --check
	python3 tests/check_defold_allocation_guard.py

# The Defold port (branch defold, docs/defold-port-plan.md): needs tools/defold/setup-defold.sh.
# The still pictures and the on-screen controls need a display server to draw into, so they run
# only where xvfb-run (and, for the pictures, ImageMagick's import) exists.
test-defold: reimpl
	tools/defold/build.sh
	python3 tests/check_defold_support.py
	python3 tests/check_defold_drawlist.py
	luajit tests/defold_input_check.lua
	luajit tests/defold_motion_check.lua
	python3 tests/check_defold_clean_source.py
	python3 tests/check_defold_schema.py
	python3 tests/check_defold_pause.py
	python3 tests/check_defold_divergences.py
	python3 tools/transition-matrix.py check --program tools/defold/mappy-headless --no-cache
	@if command -v xvfb-run >/dev/null && command -v import >/dev/null; then \
	    python3 tools/defold/still-diff.py --set && python3 tests/check_defold_screen.py; \
	else \
	    echo "test-defold: still pictures skipped (needs xvfb-run and ImageMagick import)"; \
	fi
	@if command -v xvfb-run >/dev/null; then \
	    python3 tests/check_defold_touch.py --no-build; \
	else \
	    echo "test-defold: on-screen controls skipped (needs xvfb-run)"; \
	fi

mame: $(MAME_DIR)/makefile
	test "$$(git -C $(MAME_DIR) rev-parse HEAD)" = "$(MAME_COMMIT)" || \
	    { echo "$(MAME_DIR) is not at $(MAME_TAG) $(MAME_COMMIT)" >&2; exit 1; }
	+$(MAKE) -C $(MAME_DIR) $(MAME_FLAGS)

$(MAME_DIR)/makefile:
	test -d $(MAME_GIT) || git clone --bare --depth 1 --branch $(MAME_TAG) \
	    https://github.com/mamedev/mame.git $(MAME_GIT)
	git --git-dir=$(MAME_GIT) worktree add $(MAME_DIR) $(MAME_TAG)
