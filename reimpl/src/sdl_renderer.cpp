#include "sdl_renderer.hpp"

#include "png_loader.hpp"

#include <cmath>

namespace mappy {

SdlSpriteRenderer::~SdlSpriteRenderer() {
    if (sprites_tex_) {
        SDL_DestroyTexture(sprites_tex_);
        sprites_tex_ = nullptr;
    }
}

bool SdlSpriteRenderer::init(SDL_Renderer* renderer,
                             const std::filesystem::path& sprites_png,
                             std::string& error) {
    renderer_ = renderer;
    SDL_SetHint(SDL_HINT_RENDER_SCALE_QUALITY, "0");  // crisp nearest-neighbor pixel art

    SDL_Surface* surface = load_png_surface(sprites_png, error);
    if (!surface) {
        return false;
    }

    if (surface->w != 64 * kCellSize || surface->h != 16 * kCellSize) {
        error = sprites_png.string() + ": expected 1024x256 sprite sheet";
        SDL_FreeSurface(surface);
        return false;
    }

    sprites_tex_ = SDL_CreateTextureFromSurface(renderer_, surface);
    SDL_FreeSurface(surface);
    if (!sprites_tex_) {
        error = std::string("SDL_CreateTextureFromSurface failed: ") + SDL_GetError();
        return false;
    }

    SDL_SetTextureBlendMode(sprites_tex_, SDL_BLENDMODE_BLEND);
    return true;
}

void SdlSpriteRenderer::render_frame(const SDL_Rect& viewport,
                                     const std::vector<SpriteDrawCmd>& commands) {
    SDL_RenderSetViewport(renderer_, nullptr);
    SDL_SetRenderDrawColor(renderer_, 0, 0, 0, 255);
    SDL_RenderClear(renderer_);

    SDL_RenderSetViewport(renderer_, &viewport);
    SDL_RenderSetClipRect(renderer_, nullptr);

    for (const SpriteDrawCmd& cmd : commands) {
        SDL_Rect src;
        src.x = (cmd.sprite & 0x3F) * kCellSize;
        src.y = (cmd.palette & 0x0F) * kCellSize;
        src.w = kCellSize;
        src.h = kCellSize;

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

    SDL_RenderPresent(renderer_);
}

}  // namespace mappy
