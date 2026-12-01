#ifndef MAPPY_REIMPL_SDL_RENDERER_HPP
#define MAPPY_REIMPL_SDL_RENDERER_HPP

#include "draw_commands.hpp"

#include <SDL.h>
#include <SDL_ttf.h>

#include <cstddef>
#include <filesystem>
#include <string>
#include <unordered_map>
#include <vector>

namespace mappy {

class SdlRenderer {
public:
    SdlRenderer() = default;
    ~SdlRenderer();

    SdlRenderer(const SdlRenderer&) = delete;
    SdlRenderer& operator=(const SdlRenderer&) = delete;

    bool init(SDL_Renderer* renderer, const std::filesystem::path& assets_dir, std::string& error);

    // Clear target viewport to opaque black and draw layered commands (tiles, text, sprites).
    void render_frame(const SDL_Rect& viewport, const FrameDrawList& frame);

private:
    struct TextCacheKey {
        std::string text;
        RgbColor color{};

        bool operator==(const TextCacheKey& o) const {
            return color == o.color && text == o.text;
        }
    };

    struct TextCacheKeyHash {
        std::size_t operator()(const TextCacheKey& k) const {
            std::size_t h = std::hash<std::string>{}(k.text);
            uint32_t rgb = (static_cast<uint32_t>(k.color.r) << 16)
                         | (static_cast<uint32_t>(k.color.g) << 8)
                         | static_cast<uint32_t>(k.color.b);
            return h ^ (std::hash<uint32_t>{}(rgb) + 0x9e3779b9u + (h << 6) + (h >> 2));
        }
    };

    struct CachedText {
        SDL_Texture* tex = nullptr;
        int w = 0;
        int h = 0;
    };

    void draw_tiles(const SDL_Rect& viewport, const std::vector<TileDrawCmd>& cmds);
    void draw_texts(const SDL_Rect& viewport, const std::vector<TextDrawCmd>& cmds);
    void draw_sprites(const SDL_Rect& viewport, const std::vector<SpriteDrawCmd>& cmds);
    const CachedText* get_or_render_text(const TextDrawCmd& cmd);

    SDL_Renderer* renderer_ = nullptr;
    SDL_Texture* sprites_tex_ = nullptr;
    SDL_Texture* tiles_tex_ = nullptr;
    TTF_Font* font_ = nullptr;
    std::unordered_map<TextCacheKey, CachedText, TextCacheKeyHash> text_cache_;

    static constexpr int kSpriteCell = 16;
    static constexpr int kTileCell = 8;
    static constexpr double kRefW = 224.0;
    static constexpr double kRefH = 288.0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SDL_RENDERER_HPP
