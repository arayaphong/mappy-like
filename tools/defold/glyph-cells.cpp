// glyph-cells: print the cells of the game font exactly as reimpl draws them.
//
// reimpl draws text with SDL_ttf (TTF_RenderUTF8_Solid, 8 pt, hinting off). Other rasterizers
// hint or round the outlines differently and give a few different pixels (for example in the
// infinity sign), so tools/defold/sync-assets.py builds and runs this helper to get the glyphs
// for the Defold atlas from the same library.
//
//     glyph-cells FONT.ttf FIRST LAST [FIRST LAST ...]
//
// For every code point in each half-open range [FIRST, LAST) that the font provides, one line:
// "<code point> <width> <height> <bits>", where bits holds one '0' or '1' per pixel, row by row.

#include <SDL.h>
#include <SDL_ttf.h>

#include <cstdio>
#include <cstdlib>
#include <string>

namespace {

std::string utf8(Uint32 cp) {
    std::string out;
    if (cp < 0x80) {
        out += static_cast<char>(cp);
    } else if (cp < 0x800) {
        out += static_cast<char>(0xC0 | (cp >> 6));
        out += static_cast<char>(0x80 | (cp & 0x3F));
    } else {
        out += static_cast<char>(0xE0 | (cp >> 12));
        out += static_cast<char>(0x80 | ((cp >> 6) & 0x3F));
        out += static_cast<char>(0x80 | (cp & 0x3F));
    }
    return out;
}

}  // namespace

int main(int argc, char** argv) {
    if (argc < 4 || argc % 2 != 0) {
        std::fprintf(stderr, "usage: glyph-cells FONT.ttf FIRST LAST [FIRST LAST ...]\n");
        return 2;
    }
    if (TTF_Init() != 0) {
        std::fprintf(stderr, "glyph-cells: TTF_Init failed: %s\n", TTF_GetError());
        return 1;
    }
    TTF_Font* font = TTF_OpenFont(argv[1], 8);  // same size and hinting as reimpl's SdlRenderer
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
            if (cp > 0xFFFF || !TTF_GlyphIsProvided32(font, cp)) {
                continue;
            }
            SDL_Surface* surface = TTF_RenderUTF8_Solid(font, utf8(cp).c_str(), white);
            if (!surface) {
                continue;
            }
            // Solid rendering gives an 8-bit surface: index 0 is the background.
            std::string bits;
            const auto* pixels = static_cast<const Uint8*>(surface->pixels);
            for (int y = 0; y < surface->h; ++y) {
                for (int x = 0; x < surface->w; ++x) {
                    bits += pixels[y * surface->pitch + x] != 0 ? '1' : '0';
                }
            }
            std::printf("%u %d %d %s\n", static_cast<unsigned>(cp), surface->w, surface->h, bits.c_str());
            SDL_FreeSurface(surface);
        }
    }
    TTF_CloseFont(font);
    TTF_Quit();
    return 0;
}
