CXX      ?= g++
CXXFLAGS ?= -std=c++17 -O2 -Wall -Wextra -Wpedantic
PKG_CFG  ?= pkg-config

SDL_CFLAGS := $(shell $(PKG_CFG) --cflags sdl2 SDL2_ttf)
SDL_LIBS   := $(shell $(PKG_CFG) --libs sdl2 SDL2_ttf)

ifeq ($(shell $(PKG_CFG) --exists SDL2_image && echo yes),yes)
IMG_CFLAGS := -DHAVE_SDL2_IMAGE=1 $(shell $(PKG_CFG) --cflags SDL2_image)
IMG_LIBS   := $(shell $(PKG_CFG) --libs SDL2_image)
else
IMG_CFLAGS := $(shell $(PKG_CFG) --cflags libpng)
IMG_LIBS   := $(shell $(PKG_CFG) --libs libpng)
endif

OBJ_DIR := ../build/reimpl
TARGET  := mappy
SRCS    := src/main.cpp src/sprite_test_scene.cpp src/boot_self_test_scene.cpp src/title_scene.cpp src/starring_scene.cpp src/house_map.cpp src/howto_trampoline_scene.cpp src/sdl_renderer.cpp src/png_loader.cpp
OBJS    := $(patsubst src/%.cpp,$(OBJ_DIR)/%.o,$(SRCS))
DEPS    := $(OBJS:.o=.d)

.PHONY: all clean

all: $(TARGET)

$(TARGET): $(OBJS)
	$(CXX) $(CXXFLAGS) -o $@ $(OBJS) $(SDL_LIBS) $(IMG_LIBS)

$(OBJ_DIR)/%.o: src/%.cpp
	@mkdir -p $(OBJ_DIR)
	$(CXX) $(CXXFLAGS) -MMD -MP $(SDL_CFLAGS) $(IMG_CFLAGS) -c $< -o $@

-include $(DEPS)

clean:
	rm -rf $(OBJ_DIR) $(TARGET)
