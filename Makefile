CXX ?= c++
PYTHON ?= python3
ROM ?= mappy.zip
CXXFLAGS ?= -O2 -Wall -Wextra -Wpedantic

SOURCES := src/main.cpp src/machine.cpp src/video.cpp src/peripherals.cpp src/cpu6809.cpp
CPU_CORE_DIR := build/mc6809
CPU_CORE_SOURCES := mc6809.cpp mc6809_instructions.cpp mc6809_addressing_modes.cpp
CPU_CORE_FILES := $(addprefix $(CPU_CORE_DIR)/,$(CPU_CORE_SOURCES) mc6809.hpp LICENSE)
CPU_CORE_OBJECTS := $(CPU_CORE_SOURCES:%.cpp=build/obj/mc6809/%.o)
OBJECTS := $(SOURCES:%.cpp=build/obj/%.o) $(CPU_CORE_OBJECTS)
DEPFILES := $(OBJECTS:.o=.d)

.PHONY: all clean
all: build/mappy build/mappy.assets $(CPU_CORE_DIR)/LICENSE

build/rom_program.hpp build/mappy.assets &: tools/prepare_rom.py $(ROM)
	$(PYTHON) tools/prepare_rom.py "$(ROM)" build

$(CPU_CORE_FILES) &: tools/fetch_mc6809.py
	$(PYTHON) tools/fetch_mc6809.py "$(CPU_CORE_DIR)"

build/mappy: $(OBJECTS)
	$(CXX) $(LDFLAGS) $(OBJECTS) -lX11 -ldl $(LDLIBS) -o $@

build/obj/src/machine.o: build/rom_program.hpp
build/obj/src/cpu6809.o: $(CPU_CORE_DIR)/mc6809.hpp

$(CPU_CORE_OBJECTS): build/obj/mc6809/%.o: $(CPU_CORE_DIR)/%.cpp $(CPU_CORE_DIR)/mc6809.hpp
	mkdir -p $(@D)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -Wno-unused-parameter -std=c++20 -MMD -MP -c $< -o $@

build/obj/%.o: %.cpp
	mkdir -p $(@D)
	$(CXX) $(CPPFLAGS) -Ibuild -I$(CPU_CORE_DIR) $(CXXFLAGS) -std=c++20 -MMD -MP -c $< -o $@

clean:
	rm -f build/mappy build/mappy.assets build/rom_program.hpp $(OBJECTS) $(DEPFILES)

-include $(DEPFILES)
