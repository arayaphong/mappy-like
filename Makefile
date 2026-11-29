CXX ?= c++
PYTHON ?= python3
ROM ?= mappy.zip
CXXFLAGS ?= -O2 -Wall -Wextra -Wpedantic

SOURCES := src/main.cpp src/desktop.cpp src/machine.cpp src/legacy_machine.cpp src/board.cpp src/video.cpp \
           src/peripherals.cpp src/cpu6809.cpp
CPU_CORE_DIR := build/mc6809
CPU_CORE_SOURCES := mc6809.cpp mc6809_instructions.cpp mc6809_addressing_modes.cpp
CPU_CORE_FILES := $(addprefix $(CPU_CORE_DIR)/,$(CPU_CORE_SOURCES) mc6809.hpp LICENSE)
CPU_CORE_OBJECTS := $(CPU_CORE_SOURCES:%.cpp=build/obj/mc6809/%.o)
OBJECTS := $(SOURCES:%.cpp=build/obj/%.o) $(CPU_CORE_OBJECTS)
MEDIA_OBJECTS := $(addprefix build/obj/src/,machine.o board.o video.o peripherals.o diagnostic_media.o)
DIAGNOSTIC_OBJECTS := $(MEDIA_OBJECTS) build/obj/src/cpu6809.o \
                      $(CPU_CORE_OBJECTS) build/obj/tests/board_diagnostic.o
NATIVE_DIAGNOSTIC_OBJECTS := $(MEDIA_OBJECTS) build/obj/src/native_board_diagnostic.o build/obj/src/desktop.o
DEPFILES := $(sort $(OBJECTS:.o=.d) $(DIAGNOSTIC_OBJECTS:.o=.d) $(NATIVE_DIAGNOSTIC_OBJECTS:.o=.d))

.PHONY: all clean native-diagnostic
all: build/mappy build/mappy.assets $(CPU_CORE_DIR)/LICENSE

native-diagnostic: build/native-board-diagnostic build/diagnostic.assets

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

build/diagnostic.assets: tools/make_diagnostic_assets.py
	mkdir -p $(@D)
	$(PYTHON) tools/make_diagnostic_assets.py $@

build/obj/src/legacy_machine.o: build/rom_program.hpp
build/obj/src/cpu6809.o: $(CPU_CORE_DIR)/mc6809.hpp
build/obj/tests/board_diagnostic.o: CPPFLAGS += -Isrc

$(CPU_CORE_OBJECTS): build/obj/mc6809/%.o: $(CPU_CORE_DIR)/%.cpp $(CPU_CORE_DIR)/mc6809.hpp
	mkdir -p $(@D)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -Wno-unused-parameter -std=c++20 -MMD -MP -c $< -o $@

build/obj/%.o: %.cpp
	mkdir -p $(@D)
	$(CXX) $(CPPFLAGS) -Ibuild -I$(CPU_CORE_DIR) $(CXXFLAGS) -std=c++20 -MMD -MP -c $< -o $@

clean:
	rm -f build/mappy build/board-diagnostic build/mappy.assets build/rom_program.hpp \
	      build/native-board-diagnostic build/diagnostic.assets \
	      $(sort $(OBJECTS) $(DIAGNOSTIC_OBJECTS) $(NATIVE_DIAGNOSTIC_OBJECTS)) $(DEPFILES)

-include $(DEPFILES)
