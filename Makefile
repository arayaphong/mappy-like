# MAME master: a worktree of the release in third_party/mame.revision, built with
# only the mappy driver. It stays out of this repository's history.
MAME_DIR := third_party/mame
MAME_GIT := third_party/mame.git
MAME_TAG := $(word 1,$(file < third_party/mame.revision))
MAME_COMMIT := $(word 2,$(file < third_party/mame.revision))
MAME_FLAGS := SUBTARGET=mappy SOURCES=src/mame/namco/mappy.cpp TOOLS=0 USE_QTDEBUG=0 \
              NO_USE_PORTAUDIO=1 NO_USE_PULSEAUDIO=1 NO_USE_PIPEWIRE=1 NO_USE_MIDI=1

.PHONY: mame reimpl unit

reimpl:
	+$(MAKE) -C reimpl

# Unit tests of the reimpl/ world layer against the state table
# (docs/state-unittest-plan.md). No SDL, no ROM.
UNIT_TESTS := $(basename $(notdir $(wildcard tests/unit/*_test.cpp)))
UNIT_WORLD := $(addprefix reimpl/src/world/,mappy_actor.cpp trampoline.cpp mansion_layout.cpp door.cpp round_difficulty.cpp)

unit: $(addprefix build/unit/,$(UNIT_TESTS))
	@status=0; for t in $^; do echo "== $$t"; $$t || status=1; done; exit $$status

build/unit/%: tests/unit/%.cpp $(UNIT_WORLD) $(wildcard reimpl/src/world/*.hpp reimpl/src/core/*.hpp)
	@mkdir -p build/unit
	$(CXX) -std=c++17 -O1 -Wall -Wextra -Wpedantic -Ireimpl/src $< $(UNIT_WORLD) -o $@

mame: $(MAME_DIR)/makefile
	test "$$(git -C $(MAME_DIR) rev-parse HEAD)" = "$(MAME_COMMIT)" || \
	    { echo "$(MAME_DIR) is not at $(MAME_TAG) $(MAME_COMMIT)" >&2; exit 1; }
	+$(MAKE) -C $(MAME_DIR) $(MAME_FLAGS)

$(MAME_DIR)/makefile:
	test -d $(MAME_GIT) || git clone --bare --depth 1 --branch $(MAME_TAG) \
	    https://github.com/mamedev/mame.git $(MAME_GIT)
	git --git-dir=$(MAME_GIT) worktree add $(MAME_DIR) $(MAME_TAG)
