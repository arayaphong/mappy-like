#include "platform/sdl_renderer.hpp"

#include "core/constants.hpp"
#include "platform/png_loader.hpp"
#include "platform/font_cell.hpp"

#include <algorithm>
#include <cmath>
#include <iostream>

namespace mappy {

static Uint32* codepoints(const std::string& text) {
    constexpr auto encoding = SDL_BYTEORDER == SDL_LIL_ENDIAN ? "UTF-32LE" : "UTF-32BE";
    return reinterpret_cast<Uint32*>(SDL_iconv_string(
        encoding, "UTF-8", text.c_str(), text.size() + 1));
}

SdlRenderer::~SdlRenderer() {
    for (auto& kv : smooth_glyphs_) {
        if (kv.second) SDL_DestroyTexture(kv.second);
    }
    for (auto& kv : text_cache_) {
        if (kv.second.tex) {
            SDL_DestroyTexture(kv.second.tex);
        }
    }
    text_cache_.clear();

    for (auto& kv : image_cache_) {
        if (kv.second.tex) {
            SDL_DestroyTexture(kv.second.tex);
        }
    }
    image_cache_.clear();

    if (font_) {
        TTF_CloseFont(font_);
        font_ = nullptr;
    }
}

bool SdlRenderer::init(SDL_Renderer* renderer,
                       const std::filesystem::path& assets_dir,
                       std::string& error) {
    renderer_ = renderer;
    assets_dir_ = assets_dir;
    SDL_SetHint(SDL_HINT_RENDER_SCALE_QUALITY, "0");  // crisp nearest-neighbor pixel art

    if (TTF_WasInit() == 0 && TTF_Init() != 0) {
        error = std::string("TTF_Init failed: ") + TTF_GetError();
        return false;
    }

    const auto font_ttf = assets_dir_ / "fonts" / "PatrickHand-Regular.ttf";
    font_ = TTF_OpenFont(font_ttf.c_str(), game_font::point_size);
    if (!font_) {
        error = font_ttf.string() + ": TTF_OpenFont failed: " + TTF_GetError();
        return false;
    }
    TTF_SetFontHinting(font_, TTF_HINTING_NONE);
    return true;
}

const SdlRenderer::CachedTexture* SdlRenderer::get_or_load_image(const std::string& name) {
    if (name.empty()) {
        return nullptr;
    }
    auto it = image_cache_.find(name);
    if (it != image_cache_.end()) {
        return &it->second;
    }

    const auto png_path = assets_dir_ / (name + ".png");
    std::string error;
    SDL_Surface* surf = load_png_surface(png_path, error);
    if (!surf) {
        std::cerr << "SdlRenderer: " << error << "\n";
        image_cache_.emplace(name, CachedTexture{nullptr, 0, 0});
        return nullptr;
    }

    SDL_Texture* tex = SDL_CreateTextureFromSurface(renderer_, surf);
    const int w = surf->w;
    const int h = surf->h;
    SDL_FreeSurface(surf);
    if (!tex) {
        image_cache_.emplace(name, CachedTexture{nullptr, 0, 0});
        return nullptr;
    }
    SDL_SetTextureBlendMode(tex, SDL_BLENDMODE_BLEND);

    auto [ins_it, _] = image_cache_.emplace(name, CachedTexture{tex, w, h});
    return &ins_it->second;
}

const SdlRenderer::CachedTexture* SdlRenderer::get_or_render_text(const TextDrawCmd& cmd) {
    if (cmd.text.empty() || !font_) {
        return nullptr;
    }
    TextCacheKey key{cmd.text, cmd.color};
    auto it = text_cache_.find(key);
    if (it != text_cache_.end()) {
        return &it->second;
    }

    auto* codes = codepoints(cmd.text);
    if (!codes) return nullptr;
    int count = 0;
    while (codes[count]) ++count;
    constexpr int size = game_font::size;
    SDL_Surface* argb = SDL_CreateRGBSurfaceWithFormat(0, count * size, size, 32, SDL_PIXELFORMAT_ARGB8888);
    if (!argb) {
        SDL_free(codes);
        return nullptr;
    }
    const Uint32 ink = SDL_MapRGB(argb->format, cmd.color.r, cmd.color.g, cmd.color.b);
    for (int i = 0; i < count; ++i) {
        const auto cell = game_font::cell(font_, codes[i]);
        for (int y = 0; y < size; ++y) {
            auto* row = static_cast<Uint8*>(argb->pixels) + y * argb->pitch;
            auto* dst = reinterpret_cast<Uint32*>(row) + i * size;
            for (int x = 0; x < size; ++x) dst[x] = cell[y * size + x] ? ink : 0;
        }
    }
    SDL_free(codes);

    SDL_Texture* tex = SDL_CreateTextureFromSurface(renderer_, argb);
    const int w = argb->w;
    const int h = argb->h;
    SDL_FreeSurface(argb);
    if (!tex) {
        return nullptr;
    }
    SDL_SetTextureBlendMode(tex, SDL_BLENDMODE_BLEND);

    auto [ins_it, _] = text_cache_.emplace(std::move(key), CachedTexture{tex, w, h});
    return &ins_it->second;
}

void SdlRenderer::draw_rects(const SDL_Rect& viewport, const std::vector<RectDrawCmd>& cmds) {
    if (cmds.empty()) {
        return;
    }
    SDL_SetRenderDrawBlendMode(renderer_, SDL_BLENDMODE_BLEND);
    for (const RectDrawCmd& cmd : cmds) {
        const int x0 = static_cast<int>(std::lround(cmd.rel_x * viewport.w));
        const int y0 = static_cast<int>(std::lround(cmd.rel_y * viewport.h));
        const int x1 = static_cast<int>(std::lround((cmd.rel_x + cmd.rel_w) * viewport.w));
        const int y1 = static_cast<int>(std::lround((cmd.rel_y + cmd.rel_h) * viewport.h));
        SDL_Rect rect{x0, y0, std::max(1, x1 - x0), std::max(1, y1 - y0)};
        SDL_SetRenderDrawColor(renderer_, cmd.color.r, cmd.color.g, cmd.color.b, cmd.color.a);
        SDL_RenderFillRect(renderer_, &rect);
    }
    SDL_SetRenderDrawBlendMode(renderer_, SDL_BLENDMODE_NONE);
}

// Share white coverage textures between strings, scores and ink colours.
SDL_Texture* SdlRenderer::smooth_glyph(Uint32 code) {
    auto it = smooth_glyphs_.find(code);
    if (it != smooth_glyphs_.end()) return it->second;
    constexpr int side = game_font::smooth_size;
    const auto coverage = game_font::smooth_cell(font_, code);
    std::array<Uint32, side * side> rgba;
    for (size_t i = 0; i < rgba.size(); ++i) {
        rgba[i] = 0x00ffffffu | (Uint32(coverage[i]) << 24);
    }
    auto* tex = SDL_CreateTexture(renderer_, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_STATIC, side, side);
    if (tex) {
        SDL_UpdateTexture(tex, nullptr, rgba.data(), side * sizeof(Uint32));
        SDL_SetTextureScaleMode(tex, SDL_ScaleModeLinear);
        SDL_SetTextureBlendMode(tex, SDL_BLENDMODE_BLEND);
    }
    smooth_glyphs_.emplace(code, tex);
    return tex;
}

void SdlRenderer::draw_texts(const SDL_Rect& viewport, const std::vector<TextDrawCmd>& cmds) {
    for (const TextDrawCmd& cmd : cmds) {
        if (viewport.w > kRefW) {
            auto* codes = codepoints(cmd.text);
            if (!codes) continue;
            const float sx = viewport.w / float(kRefW), sy = viewport.h / float(kRefH);
            SDL_FRect dst{float(std::lround(cmd.rel_x * kRefW)) * sx,
                          float(std::lround(cmd.rel_y * kRefH)) * sy,
                          game_font::size * sx, game_font::size * sy};
            for (auto* cp = codes; *cp; ++cp, dst.x += dst.w) {
                if (*cp == ' ') continue;
                if (auto* glyph = smooth_glyph(*cp)) {
                    SDL_SetTextureColorMod(glyph, cmd.color.r, cmd.color.g, cmd.color.b);
                    SDL_RenderCopyF(renderer_, glyph, nullptr, &dst);
                }
            }
            SDL_free(codes);
            continue;
        }
        const CachedTexture* entry = get_or_render_text(cmd);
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

void SdlRenderer::draw_images(const SDL_Rect& viewport, const std::vector<ImageDrawCmd>& cmds) {
    for (const ImageDrawCmd& cmd : cmds) {
        const CachedTexture* entry = get_or_load_image(cmd.image);
        if (!entry || !entry->tex) {
            continue;
        }
        const int src_w = (cmd.frame_w > 0) ? cmd.frame_w : entry->w;
        const int src_h = (cmd.src_h > 0) ? cmd.src_h : entry->h - cmd.src_y;
        const int src_x = (cmd.frame_w > 0) ? (cmd.frame_index * cmd.frame_w) : 0;
        SDL_Rect src{src_x, cmd.src_y, src_w, src_h};

        const double rel_w = (cmd.rel_w > 0.0) ? cmd.rel_w : (static_cast<double>(src_w) / kRefW);
        const double rel_h = (cmd.rel_h > 0.0) ? cmd.rel_h : (static_cast<double>(src_h) / kRefH);

        const int x0 = static_cast<int>(std::lround(cmd.rel_x * viewport.w));
        const int y0 = static_cast<int>(std::lround(cmd.rel_y * viewport.h));
        const int x1 = static_cast<int>(std::lround((cmd.rel_x + rel_w) * viewport.w));
        const int y1 = static_cast<int>(std::lround((cmd.rel_y + rel_h) * viewport.h));
        SDL_Rect dst{x0, y0, x1 - x0, y1 - y0};

        int flip = SDL_FLIP_NONE;
        if (cmd.flip_h) {
            flip |= SDL_FLIP_HORIZONTAL;
        }
        if (cmd.flip_v) {
            flip |= SDL_FLIP_VERTICAL;
        }
        SDL_RenderCopyEx(renderer_, entry->tex, &src, &dst,
                         0.0, nullptr, static_cast<SDL_RendererFlip>(flip));
    }
}

void SdlRenderer::draw_doors(const SDL_Rect& viewport,
                             const std::vector<DoorDrawCmd>& cmds) {
    if (cmds.empty()) {
        return;
    }

    struct PanelBox {
        double x;
        double w;
    };
    constexpr PanelBox kNormalBoxes[4] = {
        {3.0,  2.0},  // frame 0: closed door body
        {4.0,  9.0},  // frame 1: swing 1
        {4.0, 14.0},  // frame 2: swing 2
        {5.0, 16.0},  // frame 3: open
    };
    constexpr PanelBox kPowerBoxes[4] = {
        {18.0,  4.0},  // closed door body (inside 24x24 cell at +16)
        { 8.0, 13.0},  // power_open frame 0: swing 1
        { 3.0, 17.0},  // power_open frame 1: swing 2
        { 0.0, 18.0},  // power_open frame 2: open
    };

    for (const DoorDrawCmd& cmd : cmds) {
        const double u = std::clamp(cmd.progress, 0.0, 3.0);
        const int y0 = static_cast<int>(std::lround(cmd.rel_y * viewport.h));
        const int y1 = static_cast<int>(std::lround((cmd.rel_y + 24.0 / kRefH) * viewport.h));
        constexpr double kSnap = 1e-4;

        if (!cmd.is_power) {
            const CachedTexture* entry = get_or_load_image("house/door_normal");
            if (!entry || !entry->tex) {
                continue;
            }
            const int src_y = cmd.opens_right ? 0 : 24;
            bool snapped = false;
            for (int kf = 0; kf <= 3; ++kf) {
                if (std::abs(u - static_cast<double>(kf)) < kSnap) {
                    const int x0 = static_cast<int>(std::lround(cmd.rel_x * viewport.w));
                    const int x1 = static_cast<int>(std::lround((cmd.rel_x + 24.0 / kRefW) * viewport.w));
                    SDL_Rect src{kf * 24, src_y, 24, 24};
                    SDL_Rect dst{x0, y0, x1 - x0, y1 - y0};
                    SDL_RenderCopy(renderer_, entry->tex, &src, &dst);
                    snapped = true;
                    break;
                }
            }
            if (snapped) {
                continue;
            }

            const int seg = std::min(2, static_cast<int>(std::floor(u)));
            const double t = u - static_cast<double>(seg);
            const PanelBox& a = kNormalBoxes[seg];
            const PanelBox& b = kNormalBoxes[seg + 1];
            const double ax = cmd.opens_right ? a.x : (24.0 - (a.x + a.w));
            const double bx = cmd.opens_right ? b.x : (24.0 - (b.x + b.w));
            const double cur_x = ax + (bx - ax) * t;
            const double cur_w = a.w + (b.w - a.w) * t;

            const int target_frame = seg + 1;
            SDL_Rect src{target_frame * 24 + static_cast<int>(bx), src_y, static_cast<int>(b.w), 24};
            const int x0 = static_cast<int>(std::lround((cmd.rel_x + cur_x / kRefW) * viewport.w));
            const int x1 = static_cast<int>(std::lround((cmd.rel_x + (cur_x + cur_w) / kRefW) * viewport.w));
            SDL_Rect dst{x0, y0, std::max(1, x1 - x0), y1 - y0};
            SDL_RenderCopy(renderer_, entry->tex, &src, &dst);
        } else {
            const int src_y = cmd.opens_right ? 24 : 0;
            if (u < kSnap) {
                const CachedTexture* closed_tex = get_or_load_image("house/door_power");
                if (!closed_tex || !closed_tex->tex) {
                    continue;
                }
                const double post_dx = cmd.opens_right ? 0.0 : 16.0;
                const int x0 = static_cast<int>(std::lround((cmd.rel_x + post_dx / kRefW) * viewport.w));
                const int x1 = static_cast<int>(std::lround((cmd.rel_x + (post_dx + 8.0) / kRefW) * viewport.w));
                SDL_Rect src{cmd.closed_color_idx * 8, src_y, 8, 24};
                SDL_Rect dst{x0, y0, x1 - x0, y1 - y0};
                SDL_RenderCopy(renderer_, closed_tex->tex, &src, &dst);
                continue;
            }

            const CachedTexture* open_tex = get_or_load_image("house/door_power_open");
            if (!open_tex || !open_tex->tex) {
                continue;
            }
            // A pair of rows (opens left, opens right) for each open-panel color variant.
            const int open_src_y = (cmd.leaf_color_idx * 2 + (cmd.opens_right ? 1 : 0)) * 24;
            bool snapped = false;
            for (int kf = 1; kf <= 3; ++kf) {
                if (std::abs(u - static_cast<double>(kf)) < kSnap) {
                    const int x0 = static_cast<int>(std::lround(cmd.rel_x * viewport.w));
                    const int x1 = static_cast<int>(std::lround((cmd.rel_x + 24.0 / kRefW) * viewport.w));
                    SDL_Rect src{(kf - 1) * 24, open_src_y, 24, 24};
                    SDL_Rect dst{x0, y0, x1 - x0, y1 - y0};
                    SDL_RenderCopy(renderer_, open_tex->tex, &src, &dst);
                    snapped = true;
                    break;
                }
            }
            if (snapped) {
                continue;
            }

            const int seg = std::min(2, static_cast<int>(std::floor(u)));
            const double t = u - static_cast<double>(seg);
            const PanelBox& a = kPowerBoxes[seg];
            const PanelBox& b = kPowerBoxes[seg + 1];
            const double ax = cmd.opens_right ? (24.0 - (a.x + a.w)) : a.x;
            const double bx = cmd.opens_right ? (24.0 - (b.x + b.w)) : b.x;
            const double cur_x = ax + (bx - ax) * t;
            const double cur_w = a.w + (b.w - a.w) * t;

            SDL_Rect src{seg * 24 + static_cast<int>(bx), open_src_y, static_cast<int>(b.w), 24};
            const int x0 = static_cast<int>(std::lround((cmd.rel_x + cur_x / kRefW) * viewport.w));
            const int x1 = static_cast<int>(std::lround((cmd.rel_x + (cur_x + cur_w) / kRefW) * viewport.w));
            SDL_Rect dst{x0, y0, std::max(1, x1 - x0), y1 - y0};
            SDL_RenderCopy(renderer_, open_tex->tex, &src, &dst);
        }
    }
}

void SdlRenderer::draw_trampolines(const SDL_Rect& viewport,
                                   const std::vector<TrampolineDrawCmd>& cmds) {
    // Procedural parabola parameters across all deflection states:
    //   |dip| = 0   -> flat        (y0 =  0.00, d = 0.00)
    //   |dip| = 1/3 -> shallow ±2  (y0 = -0.05, d = 1.70)
    //   |dip| = 2/3 -> medium  ±4  (y0 = -0.35, d = 4.25)
    //   |dip| = 1.0 -> deep    +6  (y0 = +0.95, d = 4.80)
    auto eval_parabola = [](double abs_dip, double& y0, double& d) {
        constexpr double k1 = 1.0 / 3.0;
        constexpr double k2 = 2.0 / 3.0;
        if (abs_dip <= 1e-6) {
            y0 = 0.0;
            d = 0.0;
        } else if (abs_dip <= k1) {
            const double t = abs_dip / k1;
            y0 = -0.05 * t;
            d = 1.70 * t;
        } else if (abs_dip <= k2) {
            const double t = (abs_dip - k1) / (k2 - k1);
            y0 = -0.05 + (-0.35 - (-0.05)) * t;
            d = 1.70 + (4.25 - 1.70) * t;
        } else {
            const double t = (abs_dip - k2) / (1.0 - k2);
            y0 = -0.35 + (0.95 - (-0.35)) * t;
            d = 4.25 + (4.80 - 4.25) * t;
        }
    };

    for (const TrampolineDrawCmd& cmd : cmds) {
        const int span_px = static_cast<int>(std::lround(cmd.rel_w * kRefW));
        if (span_px <= 0) {
            continue;
        }
        const double dip = std::clamp(cmd.dip, -1.0, 1.0);
        const double sign = (dip >= 0.0) ? 1.0 : -1.0;
        double y0 = 0.0;
        double d = 0.0;
        eval_parabola(std::abs(dip), y0, d);

        const double half_w = 0.5 * static_cast<double>(span_px);
        const double center = 0.5 * static_cast<double>(span_px - 1);

        SDL_SetRenderDrawColor(renderer_, cmd.color.r, cmd.color.g, cmd.color.b, 255);
        for (int i = 0; i < span_px; ++i) {
            const double u = std::abs((static_cast<double>(i) - center) / half_w);
            double dy_px = std::round(sign * (y0 + d * (1.0 - u * u)));
            if (cmd.torn) {
                // The torn shape: only a 2 px stub at each end is left, flat.
                if (i >= 2 && i < span_px - 2) {
                    continue;
                }
                dy_px = 0.0;
            }

            const double col_rel_x0 = cmd.rel_x + static_cast<double>(i) / kRefW;
            const double col_rel_x1 = cmd.rel_x + static_cast<double>(i + 1) / kRefW;
            const double col_rel_y0 = cmd.rel_y + dy_px / kRefH;
            const double col_rel_y1 = cmd.rel_y + (dy_px + 1.0) / kRefH;

            const int x0 = static_cast<int>(std::lround(col_rel_x0 * viewport.w));
            const int x1 = static_cast<int>(std::lround(col_rel_x1 * viewport.w));
            const int py0 = static_cast<int>(std::lround(col_rel_y0 * viewport.h));
            const int py1 = static_cast<int>(std::lround(col_rel_y1 * viewport.h));
            SDL_Rect r{x0, py0, std::max(1, x1 - x0), std::max(1, py1 - py0)};
            SDL_RenderFillRect(renderer_, &r);
        }
    }
}

void SdlRenderer::render_frame(const SDL_Rect& viewport, const FrameDrawList& frame) {
    SDL_RenderSetViewport(renderer_, nullptr);
    SDL_SetRenderDrawColor(renderer_, 0, 0, 0, 255);
    SDL_RenderClear(renderer_);

    SDL_RenderSetViewport(renderer_, &viewport);
    const SDL_Rect clip{0, 0, viewport.w, viewport.h};
    SDL_RenderSetClipRect(renderer_, &clip);

    draw_images(viewport, frame.bg_images);
    draw_doors(viewport, frame.bg_doors);
    draw_trampolines(viewport, frame.bg_trampolines);
    draw_texts(viewport, frame.bg_texts);
    draw_images(viewport, frame.hud_images);
    draw_images(viewport, frame.sprites);
    draw_images(viewport, frame.fg_images);
    draw_texts(viewport, frame.fg_texts);
    draw_rects(viewport, frame.overlay_rects);
    draw_images(viewport, frame.overlay_images);
    draw_texts(viewport, frame.overlay_texts);

    SDL_RenderPresent(renderer_);
}

}  // namespace mappy
