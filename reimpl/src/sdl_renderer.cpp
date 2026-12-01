#include "sdl_renderer.hpp"

#include "png_loader.hpp"

#include <cmath>

namespace mappy {

SdlRenderer::~SdlRenderer() {
    for (auto& kv : text_cache_) {
        if (kv.second.tex) {
            SDL_DestroyTexture(kv.second.tex);
        }
    }
    text_cache_.clear();

    if (font_) {
        TTF_CloseFont(font_);
        font_ = nullptr;
    }
    if (tiles_tex_) {
        SDL_DestroyTexture(tiles_tex_);
        tiles_tex_ = nullptr;
    }
    if (sprites_tex_) {
        SDL_DestroyTexture(sprites_tex_);
        sprites_tex_ = nullptr;
    }
}

bool SdlRenderer::init(SDL_Renderer* renderer,
                       const std::filesystem::path& assets_dir,
                       std::string& error) {
    renderer_ = renderer;
    SDL_SetHint(SDL_HINT_RENDER_SCALE_QUALITY, "0");  // crisp nearest-neighbor pixel art

    if (TTF_WasInit() == 0 && TTF_Init() != 0) {
        error = std::string("TTF_Init failed: ") + TTF_GetError();
        return false;
    }

    const auto sprites_png = assets_dir / "sprites.png";
    SDL_Surface* spr_surf = load_png_surface(sprites_png, error);
    if (!spr_surf) {
        return false;
    }
    if (spr_surf->w != 64 * kSpriteCell || spr_surf->h != 16 * kSpriteCell) {
        error = sprites_png.string() + ": expected 1024x256 sprite sheet";
        SDL_FreeSurface(spr_surf);
        return false;
    }
    sprites_tex_ = SDL_CreateTextureFromSurface(renderer_, spr_surf);
    SDL_FreeSurface(spr_surf);
    if (!sprites_tex_) {
        error = std::string("SDL_CreateTextureFromSurface(sprites) failed: ") + SDL_GetError();
        return false;
    }
    SDL_SetTextureBlendMode(sprites_tex_, SDL_BLENDMODE_BLEND);

    const auto tiles_png = assets_dir / "tiles.png";
    SDL_Surface* til_surf = load_png_surface(tiles_png, error);
    if (!til_surf) {
        return false;
    }
    if (til_surf->w != 256 * kTileCell || til_surf->h != 64 * kTileCell) {
        error = tiles_png.string() + ": expected 2048x512 tile sheet";
        SDL_FreeSurface(til_surf);
        return false;
    }
    tiles_tex_ = SDL_CreateTextureFromSurface(renderer_, til_surf);
    SDL_FreeSurface(til_surf);
    if (!tiles_tex_) {
        error = std::string("SDL_CreateTextureFromSurface(tiles) failed: ") + SDL_GetError();
        return false;
    }
    SDL_SetTextureBlendMode(tiles_tex_, SDL_BLENDMODE_BLEND);

    const auto font_ttf = assets_dir / "mappy.ttf";
    font_ = TTF_OpenFont(font_ttf.c_str(), kTileCell);
    if (!font_) {
        error = font_ttf.string() + ": TTF_OpenFont failed: " + TTF_GetError();
        return false;
    }
    TTF_SetFontHinting(font_, TTF_HINTING_NONE);
    return true;
}

const SdlRenderer::CachedText* SdlRenderer::get_or_render_text(const TextDrawCmd& cmd) {
    if (cmd.text.empty() || !font_) {
        return nullptr;
    }
    TextCacheKey key{cmd.text, cmd.color};
    auto it = text_cache_.find(key);
    if (it != text_cache_.end()) {
        return &it->second;
    }

    SDL_Color fg{cmd.color.r, cmd.color.g, cmd.color.b, 255};
    SDL_Surface* indexed = TTF_RenderUTF8_Solid(font_, cmd.text.c_str(), fg);
    if (!indexed) {
        return nullptr;
    }
    SDL_Surface* argb = SDL_ConvertSurfaceFormat(indexed, SDL_PIXELFORMAT_ARGB8888, 0);
    SDL_FreeSurface(indexed);
    if (!argb) {
        return nullptr;
    }

    SDL_Texture* tex = SDL_CreateTextureFromSurface(renderer_, argb);
    const int w = argb->w;
    const int h = argb->h;
    SDL_FreeSurface(argb);
    if (!tex) {
        return nullptr;
    }
    SDL_SetTextureBlendMode(tex, SDL_BLENDMODE_BLEND);

    auto [ins_it, _] = text_cache_.emplace(std::move(key), CachedText{tex, w, h});
    return &ins_it->second;
}

void SdlRenderer::draw_tiles(const SDL_Rect& viewport, const std::vector<TileDrawCmd>& cmds) {
    for (const TileDrawCmd& cmd : cmds) {
        SDL_Rect src{
            (cmd.tile & 0xFF) * kTileCell,
            (cmd.color_group & 0x3F) * kTileCell,
            kTileCell,
            kTileCell,
        };
        const int x0 = static_cast<int>(std::lround(cmd.rel_x * viewport.w));
        const int y0 = static_cast<int>(std::lround(cmd.rel_y * viewport.h));
        const int x1 = static_cast<int>(std::lround((cmd.rel_x + cmd.rel_w) * viewport.w));
        const int y1 = static_cast<int>(std::lround((cmd.rel_y + cmd.rel_h) * viewport.h));
        SDL_Rect dst{x0, y0, x1 - x0, y1 - y0};
        SDL_RenderCopy(renderer_, tiles_tex_, &src, &dst);
    }
}

void SdlRenderer::draw_texts(const SDL_Rect& viewport, const std::vector<TextDrawCmd>& cmds) {
    for (const TextDrawCmd& cmd : cmds) {
        const CachedText* entry = get_or_render_text(cmd);
        if (!entry || !entry->tex) {
            continue;
        }
        const double rel_w = static_cast<double>(entry->w) / kRefW;
        const double rel_h = static_cast<double>(entry->h) / kRefH;
        const int x0 = static_cast<int>(std::lround(cmd.rel_x * viewport.w));
        const int y0 = static_cast<int>(std::lround(cmd.rel_y * viewport.h));
        const int x1 = static_cast<int>(std::lround((cmd.rel_x + rel_w) * viewport.w));
        const int y1 = static_cast<int>(std::lround((cmd.rel_y + rel_h) * viewport.h));
        SDL_Rect dst{x0, y0, x1 - x0, y1 - y0};
        SDL_RenderCopy(renderer_, entry->tex, nullptr, &dst);
    }
}

void SdlRenderer::draw_sprites(const SDL_Rect& viewport, const std::vector<SpriteDrawCmd>& cmds) {
    for (const SpriteDrawCmd& cmd : cmds) {
        SDL_Rect src{
            (cmd.sprite & 0x3F) * kSpriteCell,
            (cmd.palette & 0x0F) * kSpriteCell,
            kSpriteCell,
            kSpriteCell,
        };
        const int x0 = static_cast<int>(std::lround(cmd.rel_x * viewport.w));
        const int y0 = static_cast<int>(std::lround(cmd.rel_y * viewport.h));
        const int x1 = static_cast<int>(std::lround((cmd.rel_x + cmd.rel_w) * viewport.w));
        const int y1 = static_cast<int>(std::lround((cmd.rel_y + cmd.rel_h) * viewport.h));
        SDL_Rect dst{x0, y0, x1 - x0, y1 - y0};
        int flip = SDL_FLIP_NONE;
        if (cmd.flip_h) {
            flip |= SDL_FLIP_HORIZONTAL;
        }
        if (cmd.flip_v) {
            flip |= SDL_FLIP_VERTICAL;
        }
        SDL_RenderCopyEx(renderer_, sprites_tex_, &src, &dst,
                         0.0, nullptr, static_cast<SDL_RendererFlip>(flip));
    }
}

void SdlRenderer::render_frame(const SDL_Rect& viewport, const FrameDrawList& frame) {
    SDL_RenderSetViewport(renderer_, nullptr);
    SDL_SetRenderDrawColor(renderer_, 0, 0, 0, 255);
    SDL_RenderClear(renderer_);

    SDL_RenderSetViewport(renderer_, &viewport);
    SDL_RenderSetClipRect(renderer_, nullptr);

    draw_tiles(viewport, frame.bg_tiles);
    draw_texts(viewport, frame.bg_texts);
    draw_sprites(viewport, frame.sprites);
    draw_tiles(viewport, frame.fg_tiles);
    draw_texts(viewport, frame.fg_texts);

    SDL_RenderPresent(renderer_);
}

}  // namespace mappy
