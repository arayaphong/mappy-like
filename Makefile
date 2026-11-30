CXX ?= c++
PYTHON ?= python3
ROM ?= mappy.zip
CXXFLAGS ?= -O2 -Wall -Wextra -Wpedantic

CPU_CORE_DIR := build/mc6809
CPU_CORE_SOURCES := mc6809.cpp mc6809_instructions.cpp mc6809_addressing_modes.cpp
CPU_CORE_FILES := $(addprefix $(CPU_CORE_DIR)/,$(CPU_CORE_SOURCES) mc6809.hpp LICENSE)
CPU_CORE_OBJECTS := $(CPU_CORE_SOURCES:%.cpp=build/obj/mc6809/%.o)
BOARD_OBJECTS := $(addprefix build/obj/src/native/,machine.o board.o video.o peripherals.o) \
                 build/obj/src/shared/assets.o
OBJECTS := $(BOARD_OBJECTS) $(addprefix build/obj/src/native/,main.o desktop.o rom_machine.o cpu6809.o frame_output.o) \
           $(CPU_CORE_OBJECTS)
MEDIA_OBJECTS := $(BOARD_OBJECTS) build/obj/tests/diagnostics/diagnostic_media.o
DIAGNOSTIC_OBJECTS := $(MEDIA_OBJECTS) build/obj/tests/diagnostics/board_diagnostic.o \
                      build/obj/src/native/cpu6809.o $(CPU_CORE_OBJECTS)
NATIVE_DIAGNOSTIC_OBJECTS := $(MEDIA_OBJECTS) build/obj/tests/diagnostics/native_board_diagnostic.o \
                             build/obj/src/native/desktop.o
NATIVE_OUTPUT_OBJECTS := build/obj/src/native/frame_output.o
NATIVE_TRACE_SYNTHETIC_OBJECTS := $(NATIVE_OUTPUT_OBJECTS) \
                                  build/obj/tests/diagnostics/native_trace_synthetic.o
NATIVE_INJECT_OBJECTS := $(BOARD_OBJECTS) $(NATIVE_OUTPUT_OBJECTS) \
                         $(addprefix build/obj/src/native/,rom_machine.o cpu6809.o) \
                         build/obj/tests/diagnostics/native_inject.o $(CPU_CORE_OBJECTS)
# MAME master: a worktree of the release in third_party/mame.revision, built with
# only the mappy driver. It stays out of this repository's history.
MAME_DIR := third_party/mame
MAME_GIT := third_party/mame.git
MAME_TAG := $(word 1,$(file < third_party/mame.revision))
MAME_COMMIT := $(word 2,$(file < third_party/mame.revision))
MAME_FLAGS := SUBTARGET=mappy SOURCES=src/mame/namco/mappy.cpp TOOLS=0 USE_QTDEBUG=0 \
              NO_USE_PORTAUDIO=1 NO_USE_PULSEAUDIO=1 NO_USE_PIPEWIRE=1 NO_USE_MIDI=1
DEPFILES := $(sort $(OBJECTS:.o=.d) $(DIAGNOSTIC_OBJECTS:.o=.d) $(NATIVE_DIAGNOSTIC_OBJECTS:.o=.d) \
                   $(NATIVE_TRACE_SYNTHETIC_OBJECTS:.o=.d) $(NATIVE_INJECT_OBJECTS:.o=.d))

.PHONY: all clean native-diagnostic native-trace-synthetic native-inject mame
all: build/mappy build/mappy.assets $(CPU_CORE_DIR)/LICENSE

native-diagnostic: build/native-board-diagnostic build/diagnostic.assets

native-trace-synthetic: build/native-trace-synthetic

native-inject: build/native-inject

mame: $(MAME_DIR)/makefile
	test "$$(git -C $(MAME_DIR) rev-parse HEAD)" = "$(MAME_COMMIT)" || \
	    { echo "$(MAME_DIR) is not at $(MAME_TAG) $(MAME_COMMIT)" >&2; exit 1; }
	+$(MAKE) -C $(MAME_DIR) $(MAME_FLAGS)

$(MAME_DIR)/makefile:
	test -d $(MAME_GIT) || git clone --bare --depth 1 --branch $(MAME_TAG) \
	    https://github.com/mamedev/mame.git $(MAME_GIT)
	git -C $(MAME_GIT) worktree add ../mame $(MAME_TAG)

build/rom_program.hpp build/mappy.assets &: tools/prepare_rom.py $(ROM)
	$(PYTHON) tools/prepare_rom.py "$(ROM)" build

$(CPU_CORE_FILES) &: tools/fetch_mc6809.py
	$(PYTHON) tools/fetch_mc6809.py "$(CPU_CORE_DIR)"

build/mappy: $(OBJECTS)
	$(CXX) $(LDFLAGS) $(OBJECTS) -lX11 -ldl $(LDLIBS) -o $@

build/board-diagnostic: $(DIAGNOSTIC_OBJECTS)
	$(CXX) $(LDFLAGS) $(DIAGNOSTIC_OBJECTS) $(LDLIBS) -o $@

build/native-board-diagnostic: $(NATIVE_DIAGNOSTIC_OBJECTS)
	$(CXX) $(LDFLAGS) $(NATIVE_DIAGNOSTIC_OBJECTS) -lX11 -ldl $(LDLIBS) -o $@

build/native-trace-synthetic: $(NATIVE_TRACE_SYNTHETIC_OBJECTS)
	$(CXX) $(LDFLAGS) $(NATIVE_TRACE_SYNTHETIC_OBJECTS) $(LDLIBS) -o $@

build/native-inject: $(NATIVE_INJECT_OBJECTS)
	$(CXX) $(LDFLAGS) $(NATIVE_INJECT_OBJECTS) $(LDLIBS) -o $@

build/diagnostic.assets: tools/make_diagnostic_assets.py
	mkdir -p $(@D)
	$(PYTHON) tools/make_diagnostic_assets.py $@

build/obj/src/native/rom_machine.o: build/rom_program.hpp
build/obj/src/native/cpu6809.o: $(CPU_CORE_DIR)/mc6809.hpp

$(CPU_CORE_OBJECTS): build/obj/mc6809/%.o: $(CPU_CORE_DIR)/%.cpp $(CPU_CORE_DIR)/mc6809.hpp
	mkdir -p $(@D)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -Wno-unused-parameter -std=c++20 -MMD -MP -c $< -o $@

build/obj/%.o: %.cpp
	mkdir -p $(@D)
	$(CXX) $(CPPFLAGS) -Isrc -Ibuild -I$(CPU_CORE_DIR) $(CXXFLAGS) -std=c++20 -MMD -MP -c $< -o $@

clean:
	rm -f build/mappy build/board-diagnostic build/mappy.assets build/rom_program.hpp \
	      build/native-board-diagnostic build/diagnostic.assets build/native-trace-synthetic \
	      build/native-inject $(sort $(OBJECTS) $(DIAGNOSTIC_OBJECTS) $(NATIVE_DIAGNOSTIC_OBJECTS) \
	             $(NATIVE_TRACE_SYNTHETIC_OBJECTS) $(NATIVE_INJECT_OBJECTS)) $(DEPFILES)

-include $(DEPFILES)
