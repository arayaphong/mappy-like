#pragma once

#include <SDL_ttf.h>
#include <algorithm>
#include <array>

namespace game_font {

// Defold places text on an 8-pixel grid. Sample the outlines at higher
// resolution so narrow strokes survive rounding and the baseline stays fixed.
constexpr int size = 8;
constexpr int scale = 6;
constexpr int point_size = 13 * scale;
using Cell = std::array<Uint8, size * size>;

inline Cell cell(TTF_Font* font, Uint32 cp) {
    Cell result{};
    if (cp == 0x2500) {  // continuous rule under TOP 5, absent from VT323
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
    // Widen narrow glyphs by 25%, leaving at least one column between letters.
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

// Retain antialiased coverage for window rendering. The 8x8 version above
// is only for the original-resolution reference frame.
constexpr int smooth_size = size * scale;
using Coverage = std::array<Uint8, smooth_size * smooth_size>;

inline Coverage smooth_cell(TTF_Font* font, Uint32 cp) {
    Coverage result{};
    if (cp == 0x2500) {
        std::fill_n(result.begin() + 20 * smooth_size, 7 * smooth_size, 255);
        return result;
    }
    if (cp == ' ' || !TTF_GlyphIsProvided32(font, cp)) return result;
    // Synthetic bold for the supplied Regular face. Expand both sides of each stroke.
    // Keep the two small counters in the credit symbol open.
    const int stroke = cp == 0x221E ? 0 : (cp >= '0' && cp <= '9' ? 2 : 1);
    SDL_Surface* glyph = TTF_RenderGlyph32_Blended(font, cp, {255, 255, 255, 255});
    if (!glyph) return result;
    auto alpha = [glyph](int x, int y) -> Uint8 {
        if (x < 0 || y < 0 || x >= glyph->w || y >= glyph->h) return 0;
        const auto* row = static_cast<const Uint8*>(glyph->pixels) + y * glyph->pitch;
        return reinterpret_cast<const Uint32*>(row)[x] >> 24;
    };
    int left = glyph->w, right = 0, top = glyph->h, bottom = 0;
    for (int y = 0; y < glyph->h; ++y) {
        for (int x = 0; x < glyph->w; ++x) {
            if (!alpha(x, y)) continue;
            left = std::min(left, x);
            right = std::max(right, x + 1);
            top = std::min(top, y);
            bottom = std::max(bottom, y + 1);
        }
    }
    left -= stroke;
    top -= stroke;
    const int w = right + stroke - left, h = bottom + stroke - top;
    if (w > 0 && h > 0) {
        const int width = std::min((w * 5 + 2) / 4, smooth_size - 5);
        const int height = std::min(h, smooth_size - 2);
        const int x0 = (smooth_size - width) / 2;
        const int y0 = std::clamp(top - TTF_FontAscent(font) + 43, 1, smooth_size - height - 1);
        for (int y = 0; y < height; ++y) {
            for (int x = 0; x < width; ++x) {
                const int sx = left + (2 * x + 1) * w / (2 * width);
                const int sy = top + (2 * y + 1) * h / (2 * height);
                // Dilate coverage with a round brush, keeping the filled centre and soft edges.
                Uint8 ink = 0;
                for (int dy = -stroke; dy <= stroke; ++dy) {
                    for (int dx = -stroke; dx <= stroke; ++dx) {
                        if (dx * dx + dy * dy <= stroke * stroke)
                            ink = std::max(ink, alpha(sx + dx, sy + dy));
                    }
                }
                result[(y0 + y) * smooth_size + x0 + x] = ink;
            }
        }
    }
    SDL_FreeSurface(glyph);
    return result;
}

}  // namespace game_font
