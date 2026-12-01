#ifndef MAPPY_REIMPL_SDL_RENDERER_HPP
#define MAPPY_REIMPL_SDL_RENDERER_HPP

#include "sprite_test_scene.hpp"

#include <SDL.h>
#include <filesystem>
#include <string>
#include <vector>

namespace mappy {

class SdlSpriteRenderer {
public:
    SdlSpriteRenderer() = default;
    ~SdlSpriteRenderer();

    SdlSpriteRenderer(const SdlSpriteRenderer&) = delete;
    SdlSpriteRenderer& operator=(const SdlSpriteRenderer&) = delete;

    bool init(SDL_Renderer* renderer, const std::filesystem::path& sprites_png, std::string& error);

    // Clear target viewport to opaque black and draw normalized [0..1] commands.
    void render_frame(const SDL_Rect& viewport, const std::vector<SpriteDrawCmd>& commands);

private:
    SDL_Renderer* renderer_ = nullptr;
    SDL_Texture* sprites_tex_ = nullptr;
    static constexpr int kCellSize = 16;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SDL_RENDERER_HPP
