#include "boot_self_test_scene.hpp"
#include "howto_scene.hpp"
#include "scene.hpp"
#include "sdl_audio.hpp"
#include "sdl_renderer.hpp"
#include "sprite_test_scene.hpp"
#include "starring_scene.hpp"
#include "title_scene.hpp"

#include <SDL.h>
#include <SDL_ttf.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <iostream>
#include <memory>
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
constexpr int kMasterStartFrame = 410;      // master `idle` frame corresponding to reimpl frame 0

struct Options {
    bool headless = false;
    uint64_t headless_frames = 0;
    bool trace_av = false;
    int window_scale = 3;
    int fps_cap = 0;       // 0 = VSync (unless no_vsync), >0 = explicit cap (e.g. 60, 120)
    bool no_vsync = false; // disable VSync (with fps_cap == 0 -> unlimited FPS)
    int start_frame = kMasterStartFrame;  // master `idle` frame to start at in windowed mode
    std::filesystem::path input_path;
    std::filesystem::path assets_dir;
};

std::filesystem::path default_assets_dir(const char* argv0) {
    std::error_code ec;
    auto exe = std::filesystem::canonical(argv0, ec);
    if (!ec) {
        // Expect binary at <root>/reimpl/mappy -> <root>/assets
        auto root = exe.parent_path().parent_path();
        if (std::filesystem::exists(root / "assets")) {
            return root / "assets";
        }
    }
    return std::filesystem::path("assets");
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
        } else if (arg == "--no-vsync") {
            opt.no_vsync = true;
        } else if (arg == "--start-frame" || arg == "--from") {
            const char* v = need_val(arg.c_str());
            if (!v) return false;
            char* end = nullptr;
            long long n = std::strtoll(v, &end, 10);
            if (*end != '\0' || n < 0) {
                error = arg + " requires a non-negative integer master frame (e.g. 410, 802, 1017, 1975)";
                return false;
            }
            opt.start_frame = std::max(kMasterStartFrame, static_cast<int>(n));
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

int run_headless(const Options& opt, mappy::SceneSequence& sequence) {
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

    int exit_code = 0;
    {
        mappy::SdlRenderer sdl_renderer;
        std::string error;
        if (!sdl_renderer.init(renderer, opt.assets_dir, error)) {
            std::cerr << error << "\n";
            exit_code = 2;
        } else {
            sequence.reset();
            const SDL_Rect viewport{0, 0, kRefPortraitW, kRefPortraitH};
            mappy::FrameDrawList draw_list;
            std::vector<uint32_t> raw_raster(kRawRasterW * kRawRasterH, 0xFF000000u);
            const std::vector<int16_t> silence_pcm(kTraceSamples, 0);
            uint8_t header[40];

            for (uint64_t frame = 0; frame < opt.headless_frames; ++frame) {
                sequence.collect_draw_commands(draw_list);
                sdl_renderer.render_frame(viewport, draw_list);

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
                    exit_code = 2;
                    break;
                }

                sequence.advance(kMasterFrameSec);
            }
            std::fflush(stdout);
        }
    }

    SDL_DestroyRenderer(renderer);
    SDL_FreeSurface(target);
    if (TTF_WasInit()) {
        TTF_Quit();
    }
    SDL_Quit();
    return exit_code;
}

SDL_Rect letterbox_viewport(int win_w, int win_h) {
    const double scale = std::min(static_cast<double>(win_w) / kRefPortraitW,
                                  static_cast<double>(win_h) / kRefPortraitH);
    const int vw = std::max(1, static_cast<int>(std::lround(kRefPortraitW * scale)));
    const int vh = std::max(1, static_cast<int>(std::lround(kRefPortraitH * scale)));
    return SDL_Rect{(win_w - vw) / 2, (win_h - vh) / 2, vw, vh};
}

void reset_to_start_frame(mappy::SceneSequence& sequence, int start_frame) {
    sequence.reset();
    const int skip_frames = std::max(0, start_frame - kMasterStartFrame);
    for (int i = 0; i < skip_frames; ++i) {
        sequence.advance(kMasterFrameSec);
    }
    std::vector<std::string> skipped_sfx;
    sequence.drain_sfx(skipped_sfx);
}

void update_window_title(SDL_Window* window, int start_frame, bool auto_loop, int fps) {
    std::string title = "Mappy (reimpl)";
    if (start_frame > kMasterStartFrame) {
        title += " @" + std::to_string(start_frame);
    }
    if (auto_loop) {
        title += " [LOOP]";
    }
    if (fps > 0) {
        title += " - " + std::to_string(fps) + " FPS";
    }
    SDL_SetWindowTitle(window, title.c_str());
}

int run_windowed(const Options& opt, mappy::SceneSequence& sequence) {
    if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_AUDIO) != 0) {
        std::cerr << "SDL_Init(SDL_INIT_VIDEO | SDL_INIT_AUDIO) failed: " << SDL_GetError() << "\n";
        return 2;
    }

    SDL_Window* window = SDL_CreateWindow(
        "Mappy (reimpl)",
        SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
        kRefPortraitW * opt.window_scale, kRefPortraitH * opt.window_scale,
        SDL_WINDOW_SHOWN | SDL_WINDOW_RESIZABLE);
    if (!window) {
        std::cerr << "SDL_CreateWindow failed: " << SDL_GetError() << "\n";
        SDL_Quit();
        return 2;
    }

    Uint32 render_flags = SDL_RENDERER_ACCELERATED;
    if (opt.fps_cap == 0 && !opt.no_vsync) {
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

    int exit_code = 0;
    {
        mappy::SdlRenderer sdl_renderer;
        mappy::SdlAudio sdl_audio;
        std::string error;
        if (!sdl_renderer.init(renderer, opt.assets_dir, error)) {
            std::cerr << error << "\n";
            exit_code = 2;
        } else {
            std::string audio_err;
            if (!sdl_audio.init(opt.assets_dir, audio_err)) {
                std::cerr << "mappy-reimpl: audio disabled (" << audio_err << ")\n";
            }

            bool auto_loop = false;
            double fps_accum_sec = 0.0;
            int fps_frame_count = 0;
            int displayed_fps = 0;

            reset_to_start_frame(sequence, opt.start_frame);
            update_window_title(window, opt.start_frame, auto_loop, displayed_fps);

            mappy::FrameDrawList draw_list;
            std::vector<std::string> sfx_queue;
            const uint64_t perf_freq = SDL_GetPerformanceFrequency();
            uint64_t last_counter = SDL_GetPerformanceCounter();
            bool running = true;

            while (running) {
                SDL_Event ev;
                while (SDL_PollEvent(&ev)) {
                    if (ev.type == SDL_QUIT) {
                        running = false;
                    } else if (ev.type == SDL_KEYDOWN) {
                        const SDL_Keycode key = ev.key.keysym.sym;
                        if (key == SDLK_ESCAPE) {
                            running = false;
                        } else if (key == SDLK_r) {
                            sdl_audio.stop_all();
                            reset_to_start_frame(sequence, opt.start_frame);
                        } else if (key == SDLK_a) {
                            auto_loop = !auto_loop;
                            update_window_title(window, opt.start_frame, auto_loop, displayed_fps);
                            if (auto_loop && sequence.is_finished()) {
                                sdl_audio.stop_all();
                                reset_to_start_frame(sequence, opt.start_frame);
                            }
                        } else if (key == SDLK_n || key == SDLK_TAB) {
                            sdl_audio.stop_all();
                            sequence.skip_to_next_scene();
                        }
                    }
                }

                const uint64_t now = SDL_GetPerformanceCounter();
                double dt_sec = static_cast<double>(now - last_counter) / static_cast<double>(perf_freq);
                last_counter = now;
                dt_sec = std::clamp(dt_sec, 0.0, 0.25);

                fps_accum_sec += dt_sec;
                ++fps_frame_count;
                if (fps_accum_sec >= 0.25) {
                    displayed_fps = static_cast<int>(std::lround(
                        static_cast<double>(fps_frame_count) / fps_accum_sec));
                    fps_accum_sec = 0.0;
                    fps_frame_count = 0;
                    update_window_title(window, opt.start_frame, auto_loop, displayed_fps);
                }

                int win_w = 0, win_h = 0;
                SDL_GetRendererOutputSize(renderer, &win_w, &win_h);
                const SDL_Rect viewport = letterbox_viewport(win_w, win_h);

                sequence.collect_draw_commands(draw_list);
                sdl_renderer.render_frame(viewport, draw_list);

                sequence.advance(dt_sec);
                sfx_queue.clear();
                sequence.drain_sfx(sfx_queue);
                for (const std::string& sfx : sfx_queue) {
                    sdl_audio.play(sfx);
                }
                if (auto_loop && sequence.is_finished()) {
                    sdl_audio.stop_all();
                    reset_to_start_frame(sequence, opt.start_frame);
                }

                if (opt.fps_cap > 0) {
                    const double target_sec = 1.0 / static_cast<double>(opt.fps_cap);
                    const double spent = static_cast<double>(SDL_GetPerformanceCounter() - now)
                                         / static_cast<double>(perf_freq);
                    if (spent < target_sec) {
                        SDL_Delay(static_cast<Uint32>((target_sec - spent) * 1000.0));
                    }
                }
            }
        }
    }

    SDL_DestroyRenderer(renderer);
    SDL_DestroyWindow(window);
    if (TTF_WasInit()) {
        TTF_Quit();
    }
    SDL_Quit();
    return exit_code;
}

}  // namespace

int main(int argc, char** argv) {
    Options opt;
    std::string error;
    if (!parse_args(argc, argv, opt, error)) {
        std::cerr << "mappy-reimpl: " << error << "\n";
        return 2;
    }

    auto sprite_test = std::make_unique<mappy::SpriteTestScene>();
    if (!sprite_test->load(opt.assets_dir / "boot_sprite_test.tsv", error)) {
        std::cerr << "mappy-reimpl: " << error
                  << " (run `python3 tools/asset-rip.py` first)\n";
        return 2;
    }

    mappy::SceneSequence sequence;
    sequence.add_scene(std::move(sprite_test));
    sequence.add_scene(std::make_unique<mappy::BootSelfTestScene>());
    sequence.add_scene(std::make_unique<mappy::TitleScene>());
    sequence.add_scene(std::make_unique<mappy::StarringScene>());
    sequence.add_scene(std::make_unique<mappy::HowtoScene>());

    if (opt.headless) {
        return run_headless(opt, sequence);
    }
    return run_windowed(opt, sequence);
}
