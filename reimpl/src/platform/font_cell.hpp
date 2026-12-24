#pragma once

#include <SDL_ttf.h>
#include <algorithm>
#include <array>

namespace game_font {

// Both renderers place text on an 8-pixel grid. Sample the outlines at higher
// resolution so narrow strokes survive rounding and the baseline stays fixed.
constexpr int size = 8;
constexpr int scale = 6;
constexpr int point_size = 11 * scale;
using Cell = std::array<Uint8, size * size>;

inline Cell cell(TTF_Font* font, Uint32 cp) {
    Cell result{};
    if (cp == 0x2500) {  // continuous rule under TOP 5, absent from Patrick Hand
        std::fill_n(result.begin() + 3 * size, size, 1);
        return result;
    }
    if (cp == ' ' || !TTF_GlyphIsProvided32(font, cp)) return result;
    SDL_Surface* glyph = TTF_RenderGlyph32_Solid(font, cp, {255, 255, 255, 255});
    if (!glyph) return result;
    const auto* pixels = static_cast<const Uint8*>(glyph->pixels);
    int left = glyph->w, right = 0;
    for (int y = 0; y < glyph->h; ++y) {
        for (int x = 0; x < glyph->w; ++x) {
            if (pixels[y * glyph->pitch + x]) {
                left = std::min(left, x);
                right = std::max(right, x + 1);
            }
        }
    }
    const int width = right - left;
    // Widen narrow handwriting by 25%, leaving at least one column between letters.
    const int cols = std::clamp((width * 5 + 2 * scale) / (4 * scale), 1, 7);
    const int top = TTF_FontAscent(font) - 7 * scale;
    for (int row = 0; row < size && width > 0; ++row) {
        for (int col = 0; col < cols; ++col) {
            const int x0 = left + col * width / cols;
            const int x1 = left + (col + 1) * width / cols;
            int ink = 0;
            for (int y = top + row * scale; y < top + (row + 1) * scale; ++y) {
                if (y < 0 || y >= glyph->h) continue;
                for (int x = x0; x < x1; ++x) ink += pixels[y * glyph->pitch + x] != 0;
            }
            result[row * size + (size - cols) / 2 + col] = ink * 100 >= 39 * (x1 - x0) * scale;
        }
    }
    SDL_FreeSurface(glyph);
    return result;
}

}  // namespace game_font
