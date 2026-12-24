// glyph-cells: print the cells of the game font exactly as reimpl draws them.
//
// Share the same grid and sampling rules with the SDL renderer.
//     glyph-cells FONT.ttf FIRST LAST [FIRST LAST ...]
//
// For every code point in each half-open range [FIRST, LAST) that the font provides, one line:
// "<code point> <width> <height> <bits>", where bits holds one '0' or '1' per pixel, row by row.

#include <SDL.h>
#include <SDL_ttf.h>

#include <cstdio>
#include <cstdlib>
#include <string>

#include "../../reimpl/src/platform/font_cell.hpp"

int main(int argc, char** argv) {
    if (argc < 4 || argc % 2 != 0) {
        std::fprintf(stderr, "usage: glyph-cells FONT.ttf FIRST LAST [FIRST LAST ...]\n");
        return 2;
    }
    if (TTF_Init() != 0) {
        std::fprintf(stderr, "glyph-cells: TTF_Init failed: %s\n", TTF_GetError());
        return 1;
    }
    TTF_Font* font = TTF_OpenFont(argv[1], game_font::point_size);  // same size and hinting as reimpl's SdlRenderer
    if (!font) {
        std::fprintf(stderr, "glyph-cells: %s: %s\n", argv[1], TTF_GetError());
        return 1;
    }
    TTF_SetFontHinting(font, TTF_HINTING_NONE);

    const SDL_Color white{255, 255, 255, 255};
    for (int arg = 2; arg < argc; arg += 2) {
        const Uint32 first = static_cast<Uint32>(std::strtoul(argv[arg], nullptr, 0));
        const Uint32 last = static_cast<Uint32>(std::strtoul(argv[arg + 1], nullptr, 0));
        for (Uint32 cp = first; cp < last; ++cp) {
            if (cp != 0x2500 && !TTF_GlyphIsProvided32(font, cp)) continue;
            std::string bits;
            for (auto pixel : game_font::cell(font, cp)) bits += pixel ? '1' : '0';
            std::printf("%u %d %d %s\n", static_cast<unsigned>(cp),
                        game_font::size, game_font::size, bits.c_str());
        }
    }
    TTF_CloseFont(font);
    TTF_Quit();
    return 0;
}
