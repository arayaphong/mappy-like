#ifndef MAPPY_REIMPL_CORE_DRAW_COMMANDS_HPP
#define MAPPY_REIMPL_CORE_DRAW_COMMANDS_HPP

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

// High-level draw command for a full sprite or animation strip in `assets/<image>.png`.
// Coordinates are normalized [0..1] on the upright 224x288 portrait screen.
// If rel_w / rel_h <= 0.0, the renderer infers the natural size from the PNG texture dimensions.
struct ImageDrawCmd {
    std::string image;    // relative path in assets/ without ".png", e.g. "sprites/mappy", "ui/mappy_logo"
    int frame_index = 0;  // horizontal frame index when frame_w > 0
    int frame_w = 0;      // source frame width in pixels (0 = entire image)
    int src_h = 0;        // source crop height in pixels (0 = full image height)
    int src_y = 0;        // source crop top in pixels
    double rel_x = 0.0;
    double rel_y = 0.0;
    double rel_w = 0.0;
    double rel_h = 0.0;
    bool flip_h = false;
    bool flip_v = false;
};

struct RgbaColor {
    uint8_t r = 0;
    uint8_t g = 0;
    uint8_t b = 0;
    uint8_t a = 255;

    bool operator==(const RgbaColor& o) const {
        return r == o.r && g == o.g && b == o.b && a == o.a;
    }
};

struct RectDrawCmd {
    double rel_x = 0.0;
    double rel_y = 0.0;
    double rel_w = 0.0;
    double rel_h = 0.0;
    RgbaColor color{};
};

// Engine-agnostic UTF-8 text draw command rendered via PatrickHand-Regular.ttf (SDL_ttf / FreeType).
struct TextDrawCmd {
    std::string text;
    double rel_x = 0.0;  // left edge as fraction of screen width (e.g. col / 28.0)
    double rel_y = 0.0;  // top edge as fraction of screen height (e.g. row / 36.0)
    RgbColor color{};
};

// Procedural parabola trampoline drawn in background layer (no trampoline sprite PNG).
// dip in [-1.0, +1.0]: 0 = flat, +1.0 = deepest downward stretch (+6 px), -2/3 = upward rebound (-4 px).
struct TrampolineDrawCmd {
    double rel_x = 0.0;  // left anchor edge as fraction of 224
    double rel_y = 0.0;  // flat baseline top pixel as fraction of 288
    double rel_w = 0.0;  // span width as fraction of 224 (e.g. 28.0 / 224.0)
    double dip = 0.0;    // normalized deflection in [-1.0, +1.0]
    bool torn = false;   // broken: drawn split in the middle with both halves hanging
    RgbColor color{};
};

// Hybrid smooth door drawn in background layer:
// - Normal wooden door (`is_power = false`, `door_normal.png`, opens right)
// - Power / microwave door (`is_power = true`, `door_power.png` + `door_power_open.png`, opens left)
// Hits the exact 4 swing keyframes at progress = 0, 1, 2, 3 and smoothly interpolates
// hinge x and panel width in between for silky-smooth high-FPS animation.
struct DoorDrawCmd {
    double rel_x = 0.0;        // 24x24 cell left edge as fraction of 224
    double rel_y = 0.0;        // 24x24 cell top edge as fraction of 288
    double progress = 0.0;     // continuous [0.0..3.0]: 0=closed, 1=swing1, 2=swing2, 3=open
    bool is_power = false;     // false = normal door, true = power door
    bool opens_right = true;   // true = hinges on left & opens right; false = hinges on right & opens left
    int closed_color_idx = 0;  // closed color frame index for power door (0..4)
    int leaf_color_idx = 0;    // power door open-panel color variant while swinging (0..7)
};

// Layered draw list:
//   1. background images, doors, procedural trampolines & text
//   2. sprites & logos
//   3. foreground high-priority images & text
struct FrameDrawList {
    std::vector<ImageDrawCmd> bg_images;
    std::vector<DoorDrawCmd> bg_doors;
    std::vector<TrampolineDrawCmd> bg_trampolines;
    std::vector<TextDrawCmd> bg_texts;
    std::vector<ImageDrawCmd> hud_images;
    std::vector<ImageDrawCmd> sprites;
    std::vector<ImageDrawCmd> fg_images;
    std::vector<TextDrawCmd> fg_texts;
    std::vector<RectDrawCmd> overlay_rects;
    std::vector<ImageDrawCmd> overlay_images;
    std::vector<TextDrawCmd> overlay_texts;

    void clear() {
        bg_images.clear();
        bg_doors.clear();
        bg_trampolines.clear();
        bg_texts.clear();
        hud_images.clear();
        sprites.clear();
        fg_images.clear();
        fg_texts.clear();
        overlay_rects.clear();
        overlay_images.clear();
        overlay_texts.clear();
    }
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_CORE_DRAW_COMMANDS_HPP
