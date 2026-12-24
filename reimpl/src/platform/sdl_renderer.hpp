#ifndef MAPPY_REIMPL_SDL_RENDERER_HPP
#define MAPPY_REIMPL_SDL_RENDERER_HPP

#include "core/draw_commands.hpp"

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

    // Clear target viewport to opaque black and draw layered commands (text & PNG images).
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

    struct CachedTexture {
        SDL_Texture* tex = nullptr;
        int w = 0;
        int h = 0;
    };

    void draw_rects(const SDL_Rect& viewport, const std::vector<RectDrawCmd>& cmds);
    void draw_texts(const SDL_Rect& viewport, const std::vector<TextDrawCmd>& cmds);
    void draw_images(const SDL_Rect& viewport, const std::vector<ImageDrawCmd>& cmds);
    void draw_doors(const SDL_Rect& viewport, const std::vector<DoorDrawCmd>& cmds);
    void draw_trampolines(const SDL_Rect& viewport, const std::vector<TrampolineDrawCmd>& cmds);
    const CachedTexture* get_or_render_text(const TextDrawCmd& cmd);
    const CachedTexture* get_or_load_image(const std::string& name);

    SDL_Renderer* renderer_ = nullptr;
    std::filesystem::path assets_dir_;
    TTF_Font* font_ = nullptr;
    SDL_Texture* smooth_glyph(Uint32 code);
    std::unordered_map<Uint32, SDL_Texture*> smooth_glyphs_;
    std::unordered_map<std::string, CachedTexture> image_cache_;
    std::unordered_map<TextCacheKey, CachedTexture, TextCacheKeyHash> text_cache_;

    static constexpr double kRefW = 224.0;
    static constexpr double kRefH = 288.0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SDL_RENDERER_HPP
