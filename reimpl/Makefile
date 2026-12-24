CXX      ?= g++
CXXFLAGS ?= -std=c++17 -O2 -Wall -Wextra -Wpedantic
PKG_CFG  ?= pkg-config

SDL_CFLAGS    := $(shell $(PKG_CFG) --cflags sdl2 SDL2_ttf)
SDL_LIBS      := $(shell $(PKG_CFG) --libs sdl2 SDL2_ttf)
SDL2_ONLY_LIBS := $(shell $(PKG_CFG) --libs sdl2)

ifeq ($(shell $(PKG_CFG) --exists SDL2_image && echo yes),yes)
IMG_CFLAGS := -DHAVE_SDL2_IMAGE=1 $(shell $(PKG_CFG) --cflags SDL2_image)
IMG_LIBS   := $(shell $(PKG_CFG) --libs SDL2_image)
else
IMG_CFLAGS := $(shell $(PKG_CFG) --cflags libpng)
IMG_LIBS   := $(shell $(PKG_CFG) --libs libpng)
endif

OBJ_DIR    := ../build/reimpl
TARGET     := mappy
JOY_TARGET := control-setup
SRCS    := \
	src/main.cpp \
	src/core/hud.cpp \
	src/world/mansion_layout.cpp \
	src/world/trampoline.cpp \
	src/world/door.cpp \
	src/world/microwave.cpp \
	src/world/cat_actor.cpp \
	src/world/cat_side_script.cpp \
        src/world/demo_cat_script.cpp \
	src/world/gosenzo_actor.cpp \
	src/world/bell.cpp \
	src/world/trap_floor.cpp \
	src/world/item_system.cpp \
	src/world/mappy_actor.cpp \
	src/world/round_difficulty.cpp \
	src/world/mansion_world.cpp \
	src/app/cli_options.cpp \
	src/app/attract_sequence.cpp \
	src/app/input_script.cpp \
	src/app/input_recorder.cpp \
	src/app/game_session.cpp \
	src/app/pause_menu.cpp \
	src/app/headless_runner.cpp \
	src/scenes/sprite_test_scene.cpp \
	src/scenes/boot_self_test_scene.cpp \
	src/scenes/title_scene.cpp \
	src/scenes/starring_scene.cpp \
	src/scenes/howto_scene.cpp \
	src/scenes/demo_script.cpp \
	src/scenes/top5_scene.cpp \
	src/scenes/name_entry_scene.cpp \
	src/scenes/credit_scene.cpp \
	src/scenes/story_intro_scene.cpp \
	src/scenes/bonus_round_scene.cpp \
	src/scenes/play_scene.cpp \
	src/platform/png_loader.cpp \
	src/platform/sdl_renderer.cpp \
	src/platform/sdl_audio.cpp \
	src/platform/joystick_config.cpp \
	src/platform/joystick_input.cpp \
	src/platform/keyboard_input.cpp
JOY_SRCS := \
	src/joy_setup_main.cpp \
	src/platform/joystick_config.cpp \
	src/platform/joystick_input.cpp \
	src/tui/terminal.cpp \
	src/tui/setup_app.cpp
OBJS     := $(patsubst src/%.cpp,$(OBJ_DIR)/%.o,$(SRCS))
JOY_OBJS := $(patsubst src/%.cpp,$(OBJ_DIR)/%.o,$(JOY_SRCS))
DEPS     := $(patsubst $(OBJ_DIR)/%.o,$(OBJ_DIR)/%.d,$(sort $(OBJS) $(JOY_OBJS)))

.PHONY: all clean check-assets

all: $(TARGET) $(JOY_TARGET)

check-assets:
	python3 ../tools/lib/runtime_assets.py

# Keep the standalone controller setup tool independent of game media.
$(filter-out $(JOY_OBJS),$(OBJS)) $(TARGET): | check-assets

$(TARGET): $(OBJS)
	$(CXX) $(CXXFLAGS) -o $@ $(OBJS) $(SDL_LIBS) $(IMG_LIBS)

$(JOY_TARGET): $(JOY_OBJS)
	$(CXX) $(CXXFLAGS) -o $@ $(JOY_OBJS) $(SDL2_ONLY_LIBS)

$(OBJ_DIR)/%.o: src/%.cpp
	@mkdir -p $(dir $@)
	$(CXX) $(CXXFLAGS) -Isrc -MMD -MP $(SDL_CFLAGS) $(IMG_CFLAGS) -c $< -o $@

-include $(DEPS)

clean:
	rm -rf $(OBJ_DIR) $(TARGET) $(JOY_TARGET)
