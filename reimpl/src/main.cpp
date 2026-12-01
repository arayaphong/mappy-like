#include "sdl_renderer.hpp"
#include "sprite_test_scene.hpp"

#include <SDL.h>

#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <iostream>
#include <string>
#include <vector>

namespace {

constexpr int kRefPortraitW = 224;
constexpr int kRefPortraitH = 288;
constexpr int kRawRasterW = 288;
constexpr int kRawRasterH = 224;

constexpr uint64_t kClocksPerFrame = 25344;
constexpr uint32_t kTraceVersion = 2;
constexpr uint32_t kTraceSampleRate = 192000;
constexpr uint32_t kTraceSamples = 3168;
constexpr double kMasterFrameSec = 0.0165;  // 25,344 / 1,536,000 s

struct Options {
    bool headless = false;
    uint64_t headless_frames = 0;
    bool trace_av = false;
    int window_scale = 3;
    int fps_cap = 0;  // 0 = display VSync, >0 = explicit cap (e.g. 60, 120)
    std::filesystem::path input_path;
    std::filesystem::path assets_dir;
};

std::filesystem::path default_assets_dir(const char* argv0) {
    std::error_code ec;
    auto exe = std::filesystem::canonical(argv0, ec);
    if (!ec) {
        // Expect binary at <root>/reimpl/mappy -> <root>/build/assets
        auto root = exe.parent_path().parent_path();
        if (std::filesystem::exists(root / "build" / "assets")) {
            return root / "build" / "assets";
        }
    }
    return std::filesystem::path("build") / "assets";
}

bool parse_args(int argc, char** argv, Options& opt, std::string& error) {
    opt.assets_dir = default_assets_dir(argv[0]);
    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        auto need_val = [&](const char* flag) -> const char* {
            if (i + 1 >= argc) {
                error = std::string("missing value after ") + flag;
                return nullptr;
            }
            return argv[++i];
        };

        if (arg == "--headless") {
            const char* v = need_val("--headless");
            if (!v) return false;
            char* end = nullptr;
            long long n = std::strtoll(v, &end, 10);
            if (*end != '\0' || n < 1) {
                error = "--headless requires a positive frame count";
                return false;
            }
            opt.headless = true;
            opt.headless_frames = static_cast<uint64_t>(n);
        } else if (arg == "--trace-av") {
            opt.trace_av = true;
        } else if (arg == "--input") {
            const char* v = need_val("--input");
            if (!v) return false;
            opt.input_path = v;
        } else if (arg == "--assets") {
            const char* v = need_val("--assets");
            if (!v) return false;
            opt.assets_dir = v;
        } else if (arg == "--scale") {
            const char* v = need_val("--scale");
            if (!v) return false;
            opt.window_scale = std::max(1, std::atoi(v));
        } else if (arg == "--fps") {
            const char* v = need_val("--fps");
            if (!v) return false;
            opt.fps_cap = std::max(0, std::atoi(v));
        } else {
            error = "unknown argument: " + arg;
            return false;
        }
    }
    if (opt.headless && !opt.trace_av) {
        error = "--headless requires --trace-av";
        return false;
    }
    return true;
}

void write_u32_le(uint8_t* dst, uint32_t v) {
    dst[0] = static_cast<uint8_t>(v & 0xFF);
    dst[1] = static_cast<uint8_t>((v >> 8) & 0xFF);
    dst[2] = static_cast<uint8_t>((v >> 16) & 0xFF);
    dst[3] = static_cast<uint8_t>((v >> 24) & 0xFF);
}

void write_u64_le(uint8_t* dst, uint64_t v) {
    for (int i = 0; i < 8; ++i) {
        dst[i] = static_cast<uint8_t>((v >> (8 * i)) & 0xFF);
    }
}

// Rotate 224x288 upright ARGB8888 surface 90 deg CCW back to raw 288x224 MAME raster.
void portrait_to_raw_raster(const SDL_Surface* portrait, std::vector<uint32_t>& raw_out) {
    const auto* pitch_bytes = static_cast<const uint8_t*>(portrait->pixels);
    for (int ry = 0; ry < kRawRasterH; ++ry) {
        const int ux = (kRefPortraitW - 1) - ry;
        uint32_t* dst_row = raw_out.data() + ry * kRawRasterW;
        for (int rx = 0; rx < kRawRasterW; ++rx) {
            const auto* src_row = reinterpret_cast<const uint32_t*>(pitch_bytes + rx * portrait->pitch);
            dst_row[rx] = (src_row[ux] | 0xFF000000u);
        }
    }
}

int run_headless(const Options& opt, mappy::SpriteTestScene& scene) {
    setenv("SDL_VIDEODRIVER", "dummy", 0);
    setenv("SDL_AUDIODRIVER", "dummy", 0);
    if (SDL_Init(0) != 0) {
        std::cerr << "SDL_Init failed: " << SDL_GetError() << "\n";
        return 2;
    }

    SDL_Surface* target = SDL_CreateRGBSurfaceWithFormat(
        0, kRefPortraitW, kRefPortraitH, 32, SDL_PIXELFORMAT_ARGB8888);
    if (!target) {
        std::cerr << "SDL_CreateRGBSurfaceWithFormat failed: " << SDL_GetError() << "\n";
        SDL_Quit();
        return 2;
    }

    SDL_Renderer* renderer = SDL_CreateSoftwareRenderer(target);
    if (!renderer) {
        std::cerr << "SDL_CreateSoftwareRenderer failed: " << SDL_GetError() << "\n";
        SDL_FreeSurface(target);
        SDL_Quit();
        return 2;
    }

    mappy::SdlSpriteRenderer sprite_renderer;
    std::string error;
    if (!sprite_renderer.init(renderer, opt.assets_dir / "sprites.png", error)) {
        std::cerr << error << "\n";
        SDL_DestroyRenderer(renderer);
        SDL_FreeSurface(target);
        SDL_Quit();
        return 2;
    }

    const SDL_Rect viewport{0, 0, kRefPortraitW, kRefPortraitH};
    std::vector<mappy::SpriteDrawCmd> draw_cmds;
    std::vector<uint32_t> raw_raster(kRawRasterW * kRawRasterH, 0xFF000000u);
    const std::vector<int16_t> silence_pcm(kTraceSamples, 0);
    uint8_t header[40];

    for (uint64_t frame = 0; frame < opt.headless_frames; ++frame) {
        scene.collect_draw_commands(draw_cmds);
        sprite_renderer.render_frame(viewport, draw_cmds);

        if (SDL_MUSTLOCK(target)) {
            SDL_LockSurface(target);
        }
        portrait_to_raw_raster(target, raw_raster);
        if (SDL_MUSTLOCK(target)) {
            SDL_UnlockSurface(target);
        }

        std::memcpy(header, "MPNF", 4);
        write_u32_le(header + 4, kTraceVersion);
        write_u64_le(header + 8, frame);
        write_u64_le(header + 16, kClocksPerFrame * (frame + 1));
        write_u64_le(header + 24, kClocksPerFrame * frame);
        write_u32_le(header + 32, kTraceSampleRate);
        write_u32_le(header + 36, kTraceSamples);

        if (std::fwrite(header, 1, sizeof(header), stdout) != sizeof(header)
            || std::fwrite(raw_raster.data(), sizeof(uint32_t), raw_raster.size(), stdout) != raw_raster.size()
            || std::fwrite(silence_pcm.data(), sizeof(int16_t), silence_pcm.size(), stdout) != silence_pcm.size()) {
            SDL_DestroyRenderer(renderer);
            SDL_FreeSurface(target);
            SDL_Quit();
            return 2;
        }

        scene.advance(kMasterFrameSec);
    }

    std::fflush(stdout);
    SDL_DestroyRenderer(renderer);
    SDL_FreeSurface(target);
    SDL_Quit();
    return 0;
}

SDL_Rect letterbox_viewport(int win_w, int win_h) {
    const double scale = std::min(static_cast<double>(win_w) / kRefPortraitW,
                                  static_cast<double>(win_h) / kRefPortraitH);
    const int vw = std::max(1, static_cast<int>(std::lround(kRefPortraitW * scale)));
    const int vh = std::max(1, static_cast<int>(std::lround(kRefPortraitH * scale)));
    return SDL_Rect{(win_w - vw) / 2, (win_h - vh) / 2, vw, vh};
}

int run_windowed(const Options& opt, mappy::SpriteTestScene& scene) {
    if (SDL_Init(SDL_INIT_VIDEO) != 0) {
        std::cerr << "SDL_Init(SDL_INIT_VIDEO) failed: " << SDL_GetError() << "\n";
        return 2;
    }

    SDL_Window* window = SDL_CreateWindow(
        "Mappy (reimpl - sprite test)",
        SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
        kRefPortraitW * opt.window_scale, kRefPortraitH * opt.window_scale,
        SDL_WINDOW_SHOWN | SDL_WINDOW_RESIZABLE);
    if (!window) {
        std::cerr << "SDL_CreateWindow failed: " << SDL_GetError() << "\n";
        SDL_Quit();
        return 2;
    }

    Uint32 render_flags = SDL_RENDERER_ACCELERATED;
    if (opt.fps_cap == 0) {
        render_flags |= SDL_RENDERER_PRESENTVSYNC;
    }
    SDL_Renderer* renderer = SDL_CreateRenderer(window, -1, render_flags);
    if (!renderer) {
        renderer = SDL_CreateRenderer(window, -1, 0);
    }
    if (!renderer) {
        std::cerr << "SDL_CreateRenderer failed: " << SDL_GetError() << "\n";
        SDL_DestroyWindow(window);
        SDL_Quit();
        return 2;
    }

    mappy::SdlSpriteRenderer sprite_renderer;
    std::string error;
    if (!sprite_renderer.init(renderer, opt.assets_dir / "sprites.png", error)) {
        std::cerr << error << "\n";
        SDL_DestroyRenderer(renderer);
        SDL_DestroyWindow(window);
        SDL_Quit();
        return 2;
    }

    scene.reset();

    std::vector<mappy::SpriteDrawCmd> draw_cmds;
    const uint64_t perf_freq = SDL_GetPerformanceFrequency();
    uint64_t last_counter = SDL_GetPerformanceCounter();
    bool running = true;

    while (running) {
        SDL_Event ev;
        while (SDL_PollEvent(&ev)) {
            if (ev.type == SDL_QUIT) {
                running = false;
            } else if (ev.type == SDL_KEYDOWN && ev.key.keysym.sym == SDLK_ESCAPE) {
                running = false;
            } else if (ev.type == SDL_KEYDOWN && ev.key.keysym.sym == SDLK_r) {
                scene.reset();
            }
        }

        const uint64_t now = SDL_GetPerformanceCounter();
        double dt_sec = static_cast<double>(now - last_counter) / static_cast<double>(perf_freq);
        last_counter = now;
        dt_sec = std::clamp(dt_sec, 0.0, 0.25);

        int win_w = 0, win_h = 0;
        SDL_GetRendererOutputSize(renderer, &win_w, &win_h);
        const SDL_Rect viewport = letterbox_viewport(win_w, win_h);

        scene.collect_draw_commands(draw_cmds);
        sprite_renderer.render_frame(viewport, draw_cmds);

        scene.advance(dt_sec);

        if (opt.fps_cap > 0) {
            const double target_sec = 1.0 / static_cast<double>(opt.fps_cap);
            const double spent = static_cast<double>(SDL_GetPerformanceCounter() - now)
                                 / static_cast<double>(perf_freq);
            if (spent < target_sec) {
                SDL_Delay(static_cast<Uint32>((target_sec - spent) * 1000.0));
            }
        }
    }

    SDL_DestroyRenderer(renderer);
    SDL_DestroyWindow(window);
    SDL_Quit();
    return 0;
}

}  // namespace

int main(int argc, char** argv) {
    Options opt;
    std::string error;
    if (!parse_args(argc, argv, opt, error)) {
        std::cerr << "mappy-reimpl: " << error << "\n";
        return 2;
    }

    mappy::SpriteTestScene scene;
    if (!scene.load(opt.assets_dir / "boot_sprite_test.tsv", error)) {
        std::cerr << "mappy-reimpl: " << error
                  << " (run `python3 tools/asset-rip.py` first)\n";
        return 2;
    }

    if (opt.headless) {
        return run_headless(opt, scene);
    }
    return run_windowed(opt, scene);
}
