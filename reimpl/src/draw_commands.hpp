#ifndef MAPPY_REIMPL_DRAW_COMMANDS_HPP
#define MAPPY_REIMPL_DRAW_COMMANDS_HPP

#include <cstdint>
#include <string>
#include <vector>

namespace mappy {

struct RgbColor {
    uint8_t r = 255;
    uint8_t g = 255;
    uint8_t b = 255;

    bool operator==(const RgbColor& o) const {
        return r == o.r && g == o.g && b == o.b;
    }
};

// High-level draw command for a full sprite or animation strip in `build/assets/sprites/<image>.png`.
// Coordinates are normalized [0..1] on the upright 224x288 portrait screen.
// If rel_w / rel_h <= 0.0, the renderer infers the natural size from the PNG texture dimensions.
struct ImageDrawCmd {
    std::string image;    // basename in sprites/ without ".png", e.g. "mappy", "mappy_logo"
    int frame_index = 0;  // horizontal frame index when frame_w > 0
    int frame_w = 0;      // source frame width in pixels (0 = entire image)
    double rel_x = 0.0;
    double rel_y = 0.0;
    double rel_w = 0.0;
    double rel_h = 0.0;
    bool flip_h = false;
    bool flip_v = false;
};

// Engine-agnostic 8x8 graphic tile draw command in normalized [0..1] portrait screen space.
struct TileDrawCmd {
    int tile = 0;         // 0..255 cell index in tiles.png
    int color_group = 0;  // 0..63 color row in tiles.png
    double rel_x = 0.0;
    double rel_y = 0.0;
    double rel_w = 8.0 / 224.0;
    double rel_h = 8.0 / 288.0;
};

// Engine-agnostic UTF-8 text draw command rendered via mappy.ttf (SDL_ttf / FreeType).
struct TextDrawCmd {
    std::string text;
    double rel_x = 0.0;  // left edge as fraction of screen width (e.g. col / 28.0)
    double rel_y = 0.0;  // top edge as fraction of screen height (e.g. row / 36.0)
    RgbColor color{};
};

// Layered draw list matching Namco visual priority:
//   1. background tiles & text
//   2. full sprites & logos
//   3. foreground high-priority tiles & text
struct FrameDrawList {
    std::vector<TileDrawCmd> bg_tiles;
    std::vector<TextDrawCmd> bg_texts;
    std::vector<ImageDrawCmd> sprites;
    std::vector<TileDrawCmd> fg_tiles;
    std::vector<TextDrawCmd> fg_texts;

    void clear() {
        bg_tiles.clear();
        bg_texts.clear();
        sprites.clear();
        fg_tiles.clear();
        fg_texts.clear();
    }
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_DRAW_COMMANDS_HPP
